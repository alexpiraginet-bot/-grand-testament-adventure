import {END_FORWARD,type RoofLadder} from './roof-access.ts';

export type RoofLane={from:RoofLadder;to:RoofLadder;lip:number};

// One tested, reversible alley per home. Distances are in millimetres.
// Lip is measured along the climbing axis to the first support on the
// opposite curb. Lateral projections reject turns of either building,
// even when height and span remain unchanged. No inference from proximity.
type Survey=readonly [a:number,b:number,span:number,rise:number,
  lipA:number,lipB:number,sideA:number,sideB:number];
const survey:readonly Survey[]=[
  // Cafarnaum
  [176,177,19024,190,7896,7194,390,-165],
  [181,182,18632,181,7883,6247,304,440],
  [209,210,18718,-39,7638,6390,68,206],
  [226,227,18622,-432,7520,7373,-499,827],
  [300,301,19078,-47,7649,7814,719,569],
  [330,331,18404,343,7936,6125,32,-212],
  [335,336,19154,-94,7574,7432,-285,496],
  [337,338,18583,189,7955,6830,-123,157],
  [341,342,19247,29,7539,7980,-800,-174],
  [396,397,18854,346,7927,6460,-158,635],
  [422,423,18906,9,6587,7924,429,231],
  // Betsaida
  [438,439,17631,96,6922,6709,-180,-535],
  [453,454,16757,40,6621,6104,83,-58],
  [456,457,16470,386,5988,6206,502,35],
  [478,479,17846,73,6513,6606,128,781],
  [496,497,16627,75,6861,6249,290,904],
  [504,505,15808,-507,5888,5888,187,395],
  [509,510,16796,159,6820,5729,-205,-64],
  [518,519,16543,-54,7110,5436,-466,787],
  [528,529,16613,83,5569,6333,217,152],
  [539,540,16163,-227,6381,5396,-1,-138],
  [546,547,16363,-29,6024,6142,403,-177],
  [582,583,15955,-251,6078,5806,-184,-366],
  [614,615,17230,115,6377,6380,-136,-383],
  [621,622,16536,172,6619,6035,368,223],
  [632,635,17318,267,6590,6569,-220,1133],
  // Tiberíades
  [700,701,17847,-354,7791,7303,-114,37],
  [708,709,16681,-113,7216,6304,474,-570],
  [733,734,17720,269,7103,7869,494,-1019],
  [751,752,16983,-280,6977,6215,-4,328],
  [803,804,16699,-28,6399,7267,-226,-433],
  [831,832,17340,-457,6873,7500,-244,-292],
  [857,858,17757,59,7306,6452,-833,1447],
  [869,870,18205,-30,7828,7468,-688,477],
  [894,895,18083,-343,6886,6760,353,472],
  [898,899,17362,195,6065,7802,-1171,1513],
  [905,906,17367,-291,6887,7871,627,-699],
  [967,968,17001,-80,6949,6236,-358,337],
  [971,972,17326,12,6797,6409,-307,-658],
  [990,991,17505,-463,7287,7249,-482,319],
  // Corazim
  [1067,1068,15766,182,5740,5632,521,-219],
  [1117,1118,16085,-33,5282,7226,-451,-126],
  [1119,1120,15523,-218,5710,5888,131,-232],
  [1123,1124,17228,-360,5905,7237,266,-432],
  [1138,1139,16756,366,6463,7316,-182,176],
  [1156,1157,16187,503,6206,5897,193,118],
  [1158,1159,16289,39,5844,5908,77,97],
  // Magdala
  [1248,1249,16877,5,6877,6894,202,-155],
  [1298,1299,17026,-311,6709,7528,-390,180],
  [1306,1307,17232,230,7213,7092,129,-14],
  [1352,1353,16082,-322,5717,6493,-600,929],
  [1364,1365,16387,-198,6795,5890,92,-389],
  [1367,1368,16221,250,5804,5907,957,-467],
  [1389,1390,16031,-521,6063,6180,1044,-1105],
  [1408,1409,17609,497,6722,7120,432,-596],
  [1412,1413,17414,-515,6872,6953,-10,-211],
  [1418,1419,17374,-2,6459,6770,1460,-794],
  [1421,1422,16795,-199,5952,7262,646,149],
  [1445,1446,17040,-412,7604,5814,-145,767],
  [1455,1456,16067,-27,5683,6180,276,575],
  [1468,1469,17076,-181,5975,6826,-926,435],
  [1474,1475,17149,167,6410,6643,-97,-182],
  [1479,1480,18630,70,7056,7543,-193,898],
  [1490,1491,16819,-82,6483,6604,1302,1051],
  // Genesaré
  [1531,1532,17334,395,6529,6869,52,495],
  [1624,1625,17082,-14,6424,6686,-457,-116],
];

function valid(l:RoofLadder){
  const length=l.run+END_FORWARD;
  return Math.abs(Math.hypot(l.dx,l.dz)-1)<.0001&&
    Math.abs(l.y+l.rise-l.end.y)<.003&&
    Math.hypot(l.x+length*l.dx-l.end.x,l.z+length*l.dz-l.end.z)<.003;
}

/** Reject incomplete, ambiguous or changed routes in the same way on
 * the chart and in play. Occupancy is checked separately by RoofRun. */
export function roofLanes(ladders:readonly RoofLadder[]):RoofLane[]{
  const byHome=new Map<number,RoofLadder|null>();
  for(const l of ladders)byHome.set(l.home,byHome.has(l.home)?null:l);
  const lanes:RoofLane[]=[];
  for(const [first,second,span,rise,lipA,lipB,sideA,sideB] of survey){
    const a=byHome.get(first),b=byHome.get(second);
    if(!a||!b||!valid(a)||!valid(b))continue;
    const x=b.end.x-a.end.x,z=b.end.z-a.end.z;
    if(Math.abs(Math.hypot(x,z)-span/1000)>.025||
      Math.abs(b.end.y-a.end.y-rise/1000)>.015||
      x*a.dx+z*a.dz<=0||x*b.dx+z*b.dz>=0||
      Math.abs(x*a.dz-z*a.dx-sideA/1000)>.04||
      Math.abs(x*b.dz-z*b.dx-sideB/1000)>.04)continue;
    lanes.push({from:a,to:b,lip:lipA/1000},{from:b,to:a,lip:lipB/1000});
  }
  return lanes;
}

/** Keys and values are house IDs, before adding 1 for the visible name. */
export function roofCrossings(ladders:readonly RoofLadder[]):ReadonlyMap<number,number>{
  const dest=new Map<number,number>();
  for(const {from,to} of roofLanes(ladders))dest.set(from.home,to.home);
  return dest;
}
