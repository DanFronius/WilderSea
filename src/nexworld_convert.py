# Converts nexWorld's world PNG (8-bit indexed: pixel value = tile index) + world JSON into WilderSea's data:
#   grid.txt  (one line per map row, one char per cell: chr(48 + tile index))   tiles.lua  (the tile list)
# Usage: python3 nexworld_convert.py <world-XXXX.png> <world-XXXX.json> <out dir>
import struct, zlib, json, sys, os
png, js, out = sys.argv[1:4]
b = open(png, 'rb').read(); n = 8; idat = b''
while n < len(b):
    ln = struct.unpack('>I', b[n:n+4])[0]; t = b[n+4:n+8]
    if t == b'IHDR': W, H = struct.unpack('>II', b[n+8:n+16])
    if t == b'IDAT': idat += b[n+8:n+8+ln]
    n += 12 + ln
    if t == b'IEND': break
raw = zlib.decompress(idat); rows = []; prev = bytearray(W); p = 0
for y in range(H):
    f = raw[p]; line = bytearray(raw[p+1:p+1+W]); p += 1 + W
    for i in range(W):
        a = line[i-1] if i else 0; up = prev[i]; c = prev[i-1] if i else 0
        if f == 1: line[i] = (line[i] + a) & 255
        elif f == 2: line[i] = (line[i] + up) & 255
        elif f == 3: line[i] = (line[i] + ((a + up) >> 1)) & 255
        elif f == 4:
            pp = a + up - c; pa, pb, pc = abs(pp-a), abs(pp-up), abs(pp-c)
            line[i] = (line[i] + (a if pa <= pb and pa <= pc else (up if pb <= pc else c))) & 255
    rows.append(bytes(line)); prev = line
with open(os.path.join(out, 'grid.txt'), 'w') as f:
    for r in rows: f.write(''.join(chr(48 + v) for v in r) + '\n')
q = lambda s: '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'
tiles = json.load(open(js))['tiles']
with open(os.path.join(out, 'tiles.lua'), 'w') as f:
    f.write('return {\n' + ''.join('{c=%s,fg=%d,bg=%d},\n' % (q(t['char']), t['fg'], t['bg']) for t in tiles) + '}\n')
print('ok', W, H, len(tiles))
