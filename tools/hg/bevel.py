"""Mark convex block edges in UV2 for a constant-width shading chamfer."""
from collections import defaultdict
import math
from pathlib import Path
import struct


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def normal(a, b, c):
    x, y, z = sub(b, a)
    u, v, w = sub(c, a)
    n = (y*w - z*v, z*u - x*w, x*v - y*u)
    size = math.sqrt(dot(n, n))
    return tuple(s / size for s in n) if size else n


def edge_masks(faces, normals):
    # Match the positions across split normals, materials and UV seams.
    edges = defaultdict(list)
    for i, face in enumerate(faces):
        keys = [tuple(round(c, 4) for c in p) for p in face]
        for j in range(3):
            key = tuple(sorted((keys[(j+1) % 3], keys[(j+2) % 3])))
            edges[key].append((i, j))
    masks = [0] * len(faces)
    for links in edges.values():
        for i, j in links:
            origin = faces[i][(j+1) % 3]
            for k, l in links:
                # The opposite corner of a convex neighbour is behind our
                # plane. Ignore coplanar diagonals and overlapping back faces.
                if abs(dot(normals[i], normals[k])) < 0.8 and dot(normals[i], sub(faces[k][l], origin)) < -1e-5:
                    masks[i] |= 1 << j
                    break
    return masks


def mark_edges(path: Path):
    data = path.read_bytes()
    if data[:9] != struct.pack('<5sI', b'HGFF ', 2):
        raise ValueError(f'Unsupported geometry in {path}')
    offset = 9

    def read(fmt):
        nonlocal offset
        count, = struct.unpack_from('<I', data, offset)
        start = offset + 4
        offset = start + count * struct.calcsize('<' + fmt)
        return list(struct.iter_unpack('<' + fmt, data[start:offset]))

    points = read('3f')
    polygons = read('BB')
    indices = read('I')
    vertex_normals = read('3f')
    for fmt in ('4f', '6f', '2f', '2f'):
        read(fmt)
    uv2_start = offset
    uv2 = read('2f')
    if any(n != 3 for n, material in polygons) or len(indices) != 3 * len(polygons):
        raise ValueError(f'Run geo_ao to triangulate {path} before marking edges')
    if uv2 and (len(uv2) != len(indices) or any(x != i % 3 or y not in range(8, 16)
                                               for i, (x, y) in enumerate(uv2))):
        raise ValueError(f'UV2 is already in use in {path}')
    faces, normals = [], []
    for i in range(0, len(indices), 3):
        face = [points[index] for index, in indices[i:i+3]]
        n = normal(*face)
        if vertex_normals and sum(dot(n, v) for v in vertex_normals[i:i+3]) < 0:
            n = tuple(-x for x in n)
        faces.append(face)
        normals.append(n)
    masks = edge_masks(faces, normals)
    # Store corner index and a tagged three-bit mask. The vertex shader
    # reconstructs all three barycentric distances without a separate mesh.
    stream = struct.pack('<I', len(indices)) + b''.join(
        struct.pack('<6f', 0, m+8, 1, m+8, 2, m+8) for m in masks)
    if stream != data[uv2_start:offset]:
        path.write_bytes(data[:uv2_start] + stream + data[offset:])
    return sum(m.bit_count() for m in masks)
