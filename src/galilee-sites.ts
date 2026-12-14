// The reference positions and spellings are verified against the regional
// manifest. Only the playable market squares are shifted, in local metres,
// to reach gentler ground. The original geocoded positions stay unchanged.
export const GALILEE_SITES=[
  {id:'bethsaida', name:'Betsaida', x:5231.5,z:-3258.7, square:{x:5219.5,z:-3252.7}},
  {id:'tiberias', name:'Tibérias', x:-2882.5,z:11959.6, square:{x:-2692.5,z:11959.6}},
  {id:'chorazin', name:'Corazim', x:-1038.7,z:-3371.1, square:{x:-1020.7,z:-3353.1}},
  {id:'magdala', name:'Magdala', x:-5744.5,z:6014.1, square:{x:-5744.5,z:6014.1}},
  {id:'gennesaret', name:'Genesaré', x:-6336.3,z:2287.9, square:{x:-6324.3,z:2287.9}},
] as const;
export type GalileeSite=(typeof GALILEE_SITES)[number];
