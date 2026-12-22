// Use the project's own vector mark at the sizes Windows needs for a .lnk.
import sharp from 'sharp';
import {readFile,writeFile} from 'node:fs/promises';
const source=await readFile(new URL('../../public/images/lago.svg',import.meta.url));
const sizes=[16,20,24,32,40,48,64,96,128,256];
const images=await Promise.all(sizes.map(size=>sharp(source,{density:768}).resize(size,size).png().toBuffer()));
const dir=Buffer.alloc(6+16*sizes.length);
dir.writeUInt16LE(1,2);
dir.writeUInt16LE(sizes.length,4);
let offset=dir.length;
for(const [i,size] of sizes.entries()){
  const at=6+i*16;
  dir[at]=dir[at+1]=size%256;
  dir.writeUInt16LE(1,at+4);
  dir.writeUInt16LE(32,at+6);
  dir.writeUInt32LE(images[i].length,at+8);
  dir.writeUInt32LE(offset,at+12);
  offset+=images[i].length;
}
await writeFile(process.argv[2]??'Cafarnaum.ico',Buffer.concat([dir,...images]));
