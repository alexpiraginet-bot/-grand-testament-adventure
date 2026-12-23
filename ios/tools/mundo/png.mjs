// Writes RGB pixels as a PNG, without any package.
import {crc32, deflateSync} from 'node:zlib';
export function png(width, height, rgb) {
  const rows = Buffer.alloc(height * (width * 3 + 1));
  for (let j = 0; j < height; j++) Buffer.from(rgb.buffer, rgb.byteOffset + j * width * 3, width * 3).copy(rows, j * (width * 3 + 1) + 1);
  const part = (type, data) => {
    const body = Buffer.concat([Buffer.from(type, 'latin1'), data]), head = Buffer.alloc(4), tail = Buffer.alloc(4);
    head.writeUInt32BE(data.length); tail.writeUInt32BE(crc32(body));
    return Buffer.concat([head, body, tail]);
  };
  const size = Buffer.alloc(13);
  size.writeUInt32BE(width, 0); size.writeUInt32BE(height, 4); size.set([8, 2, 0, 0, 0], 8);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part('IHDR', size), part('IDAT', deflateSync(rows, {level: 9})), part('IEND', Buffer.alloc(0))]);
}
