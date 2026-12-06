"""Original static map registration math; no client access or artwork.

Reference landmarks are explicitly approximate measurements. The fitted affine
is applied equally to the public-world projection and every catalog annotation.
"""

import math


def transform(affine, x, y):
    a, b, c, d, e, f = affine
    return a * x + b * y + c, d * x + e * y + f


def compose(outer, inner):
    a, b, c, d, e, f = outer
    g, h, i, j, k, l = inner
    return [a*g+b*j, a*h+b*k, a*i+b*l+c,
            d*g+e*j, d*h+e*k, d*i+e*l+f]


def _solve(matrix, values):
    rows = [list(row) + [value] for row, value in zip(matrix, values)]
    for column in range(3):
        pivot = max(range(column, 3), key=lambda index: abs(rows[index][column]))
        if abs(rows[pivot][column]) < 1e-12:
            raise ValueError("Map landmarks must not be collinear")
        rows[column], rows[pivot] = rows[pivot], rows[column]
        divisor = rows[column][column]
        rows[column] = [value / divisor for value in rows[column]]
        for index in range(3):
            if index != column:
                factor = rows[index][column]
                rows[index] = [value - factor * reference
                               for value, reference in zip(rows[index], rows[column])]
    return [rows[index][3] for index in range(3)]


def fit_reference(landmarks, width, height):
    if len(landmarks) < 4 or width <= 0 or height <= 0:
        raise ValueError("A reference registration needs four map landmarks")
    source, target = [], []
    for landmark in landmarks:
        point, pixel = landmark.get("source"), landmark.get("pixel")
        values = list(point or []) + list(pixel or [])
        if len(values) != 4 or not all(isinstance(value, (int, float)) and not isinstance(value, bool)
                                       and math.isfinite(value) for value in values):
            raise ValueError("Invalid map landmark")
        if not all(0 <= value <= 1 for value in point) or not (0 <= pixel[0] <= width and 0 <= pixel[1] <= height):
            raise ValueError("Map landmark is outside its image")
        source.append([*point, 1])
        target.append([pixel[0] / width, pixel[1] / height])
    normal = [[sum(row[i] * row[j] for row in source) for j in range(3)] for i in range(3)]
    fitted = [_solve(normal, [sum(row[i] * point[axis] for row, point in zip(source, target))
                              for i in range(3)]) for axis in range(2)]
    affine = fitted[0] + fitted[1]
    if abs(affine[0] * affine[4] - affine[1] * affine[3]) < 1e-12:
        raise ValueError("Map registration must be invertible")
    error = max(math.hypot((transform(affine, row[0], row[1])[0] - point[0]) * width,
                           (transform(affine, row[0], row[1])[1] - point[1]) * height)
                for row, point in zip(source, target))
    return affine, error


def parchment_tiles(file_ids, width=1002, height=668):
    if len(file_ids) != 12 or len(set(file_ids)) != 12 or not all(
            isinstance(value, int) and not isinstance(value, bool) and value > 0 for value in file_ids):
        raise ValueError("A classic parchment needs twelve original client FileDataIDs")
    result = []
    for index, file_id in enumerate(file_ids):
        x, y = index % 4 * 256, index // 4 * 256
        w, h = min(256, width - x), min(256, height - y)
        if w <= 0 or h <= 0:
            raise ValueError("Invalid classic parchment dimensions")
        u, v = w / 256, h / 256
        result.append([file_id, x, y, w, h, 0, 0, 0, v, u, 0, u, v, 0])
    return result


def reproject_catalog(dungeon, floor_id, affine):
    def point(record):
        if record.get("floorID") == floor_id:
            record["x"], record["y"] = transform(affine, record["x"], record["y"])
            if not (0 <= record["x"] <= 1 and 0 <= record["y"] <= 1):
                raise ValueError("Reprojected annotation is outside its map")
    for route in dungeon["routes"]:
        for key in ("stops", "links", "notes"):
            for record in route[key]:
                point(record)
        for path in route["paths"]:
            if path["floorID"] == floor_id:
                coordinates = path["points"]
                for index in range(0, len(coordinates), 2):
                    record = {"floorID": floor_id, "x": coordinates[index], "y": coordinates[index + 1]}
                    point(record)
                    coordinates[index:index + 2] = [record["x"], record["y"]]
