#!/usr/bin/env python3
"""Fetches the measurements that the maps in Resources/Maps are made of: about 520 MB. The game itself does not need them.

Usage: scripts/fetch-terrain.py <folder>

Heights and water masks come from the Copernicus DEM GLO-90, land cover from ESA WorldCover 2021, both from the open data
buckets on AWS. Resources/Maps/SOURCES.md tells under which terms. What is in the folder already is not fetched again.
"""
import concurrent.futures
import math
import os
import re
import struct
import sys
import urllib.error
import urllib.request

DEM = "https://copernicus-dem-90m.s3.amazonaws.com/"
COVER = "https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/map/ESA_WorldCover_10m_2021_v200_%s_Map.tif"
HALF = 122_000  # metres from the middle of a map to its edges, and a little more


def middles():
    """Latitude and longitude of the middle of each map, from the game's own list."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../Sources/SkyCore/Region.swift")
    with open(path, encoding="utf8") as file:
        found = re.findall(r"case \.\w+: return \((-?[\d.]+), (-?[\d.]+)\)", file.read())
    return [(float(latitude), float(longitude)) for latitude, longitude in found]


def reach(latitude):
    return HALF / 111_200, HALF / (111_320 * math.cos(math.radians(latitude)))


def squares(step):
    """South-west corners of all squares of so many degrees that lie under a map, and the maps above each."""
    out = {}
    for latitude, longitude in middles():
        high, wide = reach(latitude)
        for south in range(step * math.floor((latitude - high) / step), step * math.floor((latitude + high) / step) + 1, step):
            for west in range(step * math.floor((longitude - wide) / step), step * math.floor((longitude + wide) / step) + 1, step):
                out.setdefault((south, west), []).append((latitude, longitude))
    return out


def corner(south, west):
    return f"{'N' if south >= 0 else 'S'}{abs(south):02d}", f"{'E' if west >= 0 else 'W'}{abs(west):03d}"


def fetch(url, first=None, last=None):
    """The file, or some of its bytes. None when there is no such file: squares of open sea are left out."""
    problem = None
    for _ in range(5):
        try:
            request = urllib.request.Request(url, headers={} if first is None else {"Range": f"bytes={first}-{last}"})
            with urllib.request.urlopen(request, timeout=60) as answer:
                return answer.read()
        except urllib.error.HTTPError as error:
            if error.code in (403, 404):
                return None
            problem = error
        except OSError as error:
            problem = error
    raise RuntimeError(f"{url}: {problem}")


def keep(path, data):
    with open(path + ".part", "wb") as file:
        file.write(data)
    os.replace(path + ".part", path)


def heights(folder, square):
    north, east = corner(*square)
    name = f"Copernicus_DSM_COG_30_{north}_00_{east}_00_"
    total = 0
    for kind, place in (("dem", "DEM/" + name + "DEM.tif"), ("wbm", "DEM/AUXFILES/" + name + "WBM.tif")):
        path = os.path.join(folder, kind, f"{north}{east}.tif")
        if os.path.exists(path):
            continue
        data = fetch(DEM + name + place)
        if data is not None:
            keep(path, data)
            total += len(data)
    return total


def directories(data):
    """Tags of every picture in a TIFF file: the first is the full one, the others are smaller copies."""
    at, out = struct.unpack_from("<I", data, 4)[0], []
    while at and at + 2 < len(data):
        count, tags = struct.unpack_from("<H", data, at)[0], {}
        for index in range(count):
            tag, kind, number, value = struct.unpack_from("<HHII", data, at + 2 + index * 12)
            tags[tag] = value & 0xFFFF if kind == 3 and number == 1 else value
            if tag == 324:
                tags["blocks"] = number
        out.append(tags)
        at = struct.unpack_from("<I", data, at + 2 + count * 12)[0]
    return out


def cover(folder, square, maps):
    """Only the blocks under the maps, from the copy with 20 m to a point, each as it is in the file."""
    south, west = square
    name = "".join(corner(south, west))
    url, size, block = COVER % name, 18_000, 1_024
    head = fetch(url, 0, 131_071)
    if head is None:
        return 0
    tags = next(tags for tags in directories(head) if tags[256] == size)
    if tags[259] != 8 or tags.get(317, 1) != 1 or tags[322] != block:
        raise RuntimeError(f"{url} is packed in another way than expected")
    count, across = tags["blocks"], -(-size // block)
    starts, lengths = (struct.unpack_from(f"<{count}I", head, tags[tag]) for tag in (324, 325))
    wanted = set()
    for latitude, longitude in maps:
        high, wide = reach(latitude)

        def number(degrees):
            return max(0, min(size - 1, int(degrees / 3 * size))) // block

        for row in range(number(south + 3 - latitude - high), number(south + 3 - latitude + high) + 1):
            for column in range(number(longitude - wide - west), number(longitude + wide - west) + 1):
                wanted.add(row * across + column)
    os.makedirs(os.path.join(folder, "cover", name), exist_ok=True)

    def path(index):
        return os.path.join(folder, "cover", name, f"{index // across}_{index % across}.z")

    # Neighbours in the file come in one request.
    runs = []
    for index in sorted(index for index in wanted if not os.path.exists(path(index))):
        if runs and index == runs[-1][-1] + 1 and 0 <= starts[index] - starts[index - 1] - lengths[index - 1] < 4_096:
            runs[-1].append(index)
        else:
            runs.append([index])
    total = 0
    for run in runs:
        first = starts[run[0]]
        data = fetch(url, first, starts[run[-1]] + lengths[run[-1]] - 1)
        total += len(data)
        for index in run:
            keep(path(index), data[starts[index] - first:starts[index] - first + lengths[index]])
    return total


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    folder = sys.argv[1]
    for kind in ("dem", "wbm", "cover"):
        os.makedirs(os.path.join(folder, kind), exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(10) as pool:
        for what, jobs in (
            ("heights and water", [pool.submit(heights, folder, square) for square in squares(1)]),
            ("land cover", [pool.submit(cover, folder, square, maps) for square, maps in squares(3).items()]),
        ):
            total = sum(job.result() for job in jobs)
            print(f"{what}: {len(jobs)} squares, {total / 1e6:.1f} MB fetched")


if __name__ == "__main__":
    main()
