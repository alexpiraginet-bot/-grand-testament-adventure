// Original, short physical sound effects. Mono PCM is baked once on first
// use, then each play can vary its speed, position and level independently.
export const FOLEY_RATE=24000;
const durations={
  dirt:.37,stone:.32,shore:.42,deck:.41,wade:.48,mud:.4,straw:.4,hoof:.36,peck:.10,
  latch:.69,grain:.45,clay:.37,coin:.36,pour:.89,grind:.82,ember:.38,
  linen:.32,page:.29,basket:.37,wood:.28,net:.42,
  brush:.34,settle:.25,plunge:.79,pull:.49,skip:.128,inhale:.398,
  warp:.58,corks:.319,handle:.383,gangway:.436,hitch:.418,
};
export type Foley=keyof typeof durations;
export type Footing='dirt'|'stone'|'shore'|'deck'|'wade'|'mud'|'straw';
const tau=2*Math.PI;

/** Decaying modes represent materials. Filtered friction and small loose
 * impacts supply the parts of a sound that do not have a definite pitch. */
export function bakeFoley(kind:Foley,variant=0):Float32Array{
  const rate=FOLEY_RATE,n=Math.ceil(rate*durations[kind]);
  const out=new Float32Array(n);
  let seed=0x9747b28c^variant;
  for(const c of kind)seed=Math.imul(seed^c.charCodeAt(0),16777619);
  const random=()=>((seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296);
  // 'life' is an amplitude time constant. All layers have finite tails
  // and a short rise to avoid a discontinuity at sub-frame offsets.
  function ring(at:number,f:number,life:number,level:number,shift=0){
    const start=Math.floor(at*rate),end=Math.min(n,start+Math.ceil(6.5*life*rate));
    const fade=Math.exp(-1/(life*rate)),rise=1/(rate*Math.min(.0013,life*.2));
    let gain=level,phase=0;
    for(let i=start;i<end;i++){
      const frame=i-start;
      phase+=tau*(f+shift*Math.min(1,frame/(life*rate)))/rate;
      out[i]+=gain*Math.min(1,frame*rise)*Math.sin(phase);
      gain*=fade;
    }
  }
  function rub(at:number,life:number,level:number,low:number,high:number,attack=.004){
    const start=Math.floor(at*rate),end=Math.min(n,start+Math.ceil(5.5*life*rate));
    const a=1-Math.exp(-tau*low/rate),b=1-Math.exp(-tau*high/rate);
    const fade=Math.exp(-1/(life*rate)),rise=1/(attack*rate);
    let x=0,y=0,gain=level;
    for(let i=start;i<end;i++){
      const v=2*random()-1;
      x+=a*(v-x);y+=b*(v-y);
      out[i]+=gain*Math.min(1,(i-start)*rise)*(y-x);gain*=fade;
    }
  }
  function scrape(at:number,span:number,level:number,low:number,high:number){
    const bursts=Math.ceil(span*82);
    for(let i=0;i<bursts;i++){
      const t=random(),width=.003+random()*.023,amp=level*(.22+random())*Math.sin(Math.PI*t);
      rub(at+t*span,width,amp,low*(.57+.72*random()),high*(.56+.61*random()),width*.46);
    }
  }
  function grit(at:number,spread:number,total:number,level:number){
    for(let i=0;i<total;i++){
      const t=random(),f=535+random()*4250;
      const delay=at+spread*t;
      ring(delay,f,.0009+random()*.0013,level*(.26+.38*random())*(1-t*.6),-f*.07);
      rub(delay,.0014+random()*.003,level*(1.2+random()),290+random()*890,f+1420,.0005);
    }
  }
  function drops(at:number,spread:number,total:number,level:number){
    for(let i=0;i<total;i++){
      const f=282+random()**2*1450,t=at+random()*spread;
      ring(t,f,.002+random()*.007,level*(.052+.23*random()),f*(.1+.095*random()));
      rub(t,.003+random()*.009,level*(.34+random()),f*.73,f*3.1,.001);
    }
  }
  function plank(at:number,f:number,level:number){
    // Irregular low-Q modes. Softer contacts carry a much shorter ring.
    for(const [m,life,amp] of [[.71,.023,.2],[1,.017,.31],[1.23,.024,.135],[2.54,.012,.145],[3.81,.01,.121],[5.13,.007,.104]]){
      ring(at+random()*.0014,f*m,life,level*amp,-f*.03);
    }
    rub(at,.017,1.47*level,185,3160,.0014);
    rub(at+.005,.032,1.14*level,96,490,.005);
  }
  switch(kind){
    case 'dirt':case 'stone':case 'shore':case 'deck':case 'wade':case 'mud':case 'straw':{
      const wet=kind==='wade',hard=kind==='deck'||kind==='stone';
      // Heel contact, sole rolling forward and loose grit at toe-off.
      for(const [at,amp] of [[.014,1],[hard?.067:.091,.52]]){
        const f=hard?137:103;
        ring(at,f,.025,.199*amp,-f*.18);
        rub(at,.037,1.18*amp,45,hard?1050:347,hard?.003:.009);
        rub(at,.044,(wet?.08:.182)*amp,510,hard?4150:3500,.013);
      }
      if(kind==='deck'){
        plank(.019,123,.46);scrape(.063,.166,.097,360,2170);
        ring(.034,94,.061,.084);
      }
      if(kind==='stone'){
        ring(.019,1108,.008,.088);ring(.022,1905,.006,.06);
        scrape(.011,.122,.151,290,4400);rub(.094,.061,.183,470,3510,.036);
      }
      if(kind==='shore'||kind==='dirt'||kind==='straw'){
        const sand=kind!=='dirt';
        scrape(0,.141,.244,110,1850);
        scrape(.067,sand?.256:.162,sand?.184:.128,470,3900);
        grit(.019,.201,sand?41:22,.071);
        rub(.078,.086,.214,470,3160,.05);
      }
      if(kind==='mud'){drops(.034,.134,20,.079);scrape(.003,.227,.225,150,1180);}
      if(wet){
        drops(.017,.238,38,.115);rub(.023,.107,.41,612,6250,.039);
        scrape(0,.229,.214,1260,6200);drops(.269,.088,7,.11);
      }
      break;
    }
    case 'hoof':
      plank(.001,212,.64);plank(.128,147,.41);
      scrape(.032,.137,.214,237,1640);grit(.012,.194,19,.083);
      break;
    case 'peck':
      ring(0,914,.004,.129,-36);ring(.003,1740,.003,.08);
      grit(.002,.039,7,.105);rub(.001,.011,.55,610,4840,.0009);
      break;
    case 'latch':
      // A wooden bolt, short hinge friction as the leaf rotates and a
      // lower contact just before the door reaches its final angle.
      plank(.001,295,.46);plank(.051,172,.45);
      for(let i=0;i<21;i++){
        const t=i/21,f=376-97*t+random()*28,amp=.013+.069*Math.sin(Math.PI*t);
        ring(.109+t*.395,f,.029,amp,14);ring(.111+t*.395,f*2.08,.014,.42*amp,-20);
      }
      scrape(.069,.466,.187,207,2350);
      rub(.09,.16,.26,130,1650,.065);plank(.566,114,.77);plank(.598,292,.27);
      break;
    case 'grain':grit(.006,.32,97,.17);scrape(.003,.25,.185,870,6160);break;
    case 'clay':
      // Glazed vessel with weakly inharmonic, rapidly damped modes.
      for(const [f,amp] of [[418,.25],[794,.19],[1151,.26],[1510,.147],[2176,.134],[2995,.13],[3612,.105]]){
        ring(.082,f,.025+random()*.016,amp);ring(.119,f*1.003,.021,amp*.36);
      }
      scrape(.004,.117,.31,390,3010);plank(.079,145,.57);rub(.082,.009,.73,680,5400,.001);break;
    case 'coin':
      scrape(.003,.122,.18,330,2050);
      for(const [at,k,amp] of [[.027,1,.48],[.046,.92,.315],[.077,1.053,.389],[.132,.95,.158]]){
        for(const [f,p,a] of [[2010,.016,.41],[3984,.021,.47],[5271,.025,.34],[6731,.017,.29],[7833,.011,.17]])
          ring(at,k*f,p,amp*a);
        rub(at,.013,amp*1.5,1220,8510,.0006);
      }
      break;
    case 'pour':
      for(let i=0;i<6;i++)rub(.01+i*.1,.076,.193,350+i*32,4510,.056);
      scrape(.028,.529,.089,1200,6170);
      drops(.02,.588,173,.12);drops(.632,.137,8,.16);break;
    case 'grind':
      for(const t of [0,.34]){
        rub(t,.118,1.45,110,620,.049);rub(t,.13,.45,670,3900,.056);
        grit(t,.268,43,.12);ring(t+.012,169,.077,.085,-38);
      }
      break;
    case 'ember':rub(0,.114,.65,182,2900,.029);grit(.007,.234,14,.16);break;
    case 'page':
      rub(0,.059,.41,470,5000,.022);rub(.076,.053,.37,1100,8100,.01);
      rub(.145,.029,.69,150,2100);ring(.15,173,.013,.15,-41);break;
    case 'linen':
      rub(0,.073,.61,140,1410,.05);scrape(.019,.206,.143,340,3170);break;
    case 'brush':
      // Sleeve folds brushing past each other. No rigid-body impact.
      rub(0,.055,.39,115,810,.032);scrape(.013,.107,.107,510,3560);
      rub(.074,.065,.51,260,2350,.064);scrape(.11,.15,.144,315,1810);
      break;
    case 'settle':
      // A short, cushioned heel-to-sole roll under the recorded surface.
      rub(0,.035,1.24,54,412,.009);rub(.018,.047,.97,38,230,.014);
      ring(.008,108,.029,.102,-29);rub(.052,.027,.29,130,868,.016);
      break;
    case 'plunge':
      // Water first displaces in a dense sheet, then collapses into a
      // higher, lighter spray. A few returning drops outlive that sheet.
      rub(0,.075,1.06,58,526,.013);rub(.013,.093,.42,210,2280,.035);
      rub(.061,.146,.36,495,5550,.074);scrape(.029,.265,.137,920,4600);
      drops(.047,.23,48,.113);rub(.218,.114,.43,130,1210,.084);
      drops(.264,.291,26,.154);drops(.508,.19,6,.094);
      break;
    case 'inhale':
      // Short, unvoiced intake. Broad, damped air resonances open and
      // fall away together as the swimmer closes their mouth again.
      for(const [frequency,end,damping,amp] of [[510,640,.942,.023],[1380,1030,.91,.034],[2440,1910,.883,.025]]){
        const a=2*damping*Math.cos(tau*frequency/rate),b=damping*damping;
        const change=2*damping*Math.cos(tau*end/rate)-a;
        let y=0,z=0;
        for(let i=0;i<n;i++){
          const u=i/n,v=(a+u*change)*y-b*z+(2*random()-1);
          out[i]+=(v-z)*amp*Math.min(1,4.3*u)*(1-u)*(1-u);
          z=y;y=v;
        }
      }
      rub(.049,.089,.054,360,2630,.047);break;
    case 'pull':
      // The hollow swish of submerged hands. Quieter, lower grains
      // precede the broken surface as the arms fold back in.
      rub(0,.085,.91,101,648,.025);rub(.056,.097,.48,263,1970,.061);
      scrape(.09,.22,.104,820,3910);drops(.108,.203,32,.14);
      rub(.143,.083,.19,822,4950,.05);drops(.295,.101,7,.083);
      break;
    case 'skip':
      // A single air cavity closing behind a pebble at a shallow angle.
      rub(0,.009,.38,613,3840,.0014);rub(.004,.017,.28,230,1110);
      ring(.003,712,.011,.145,189);ring(.006,1308,.007,.047,168);
      drops(.011,.056,6,.079);break;
    case 'gangway':
      // Wet boards slide over the raised lip. Lossy low modes die in
      // the crosspieces as the far end takes the load on the gunwale.
      rub(.001,.123,.57,76,708,.046);scrape(.011,.283,.145,288,2170);
      for(const t of [.031,.067,.121,.187,.244]){
        const f=206+44*random();
        ring(t,f,.017,.036,-31);rub(t,.017,.29,165,1530,.004);
      }
      rub(.205,.062,.51,75,403,.043);
      plank(.283,154,.235);plank(.316,119,.149);
      ring(.289,87,.031,.061,-8);break;
    case 'hitch':
      // Last board against the curb, followed by hemp pulling tight
      // around a wooden post. Keep the closure shorter than the launch.
      rub(.002,.076,.48,121,816,.021);scrape(.001,.16,.147,235,1840);
      plank(.064,145,.159);rub(.096,.071,.35,363,2370,.052);
      scrape(.117,.156,.122,520,3150);
      ring(.203,257,.029,.049,22);ring(.207,426,.018,.021,19);
      rub(.202,.032,.24,133,989,.016);break;
    case 'warp':
      // The last turns of a wet mooring line slip across the post,
      // releasing tension in the hull. The fibres lose pitch as they go.
      rub(.002,.11,.43,120,940,.038);scrape(.01,.285,.123,255,3210);
      for(let i=0;i<11;i++){
        const u=i/11,f=279-98*u+21*random(),t=.052+.092*u+.131*u*u;
        const level=.063*Math.sin(Math.PI*u);
        ring(t,f,.022,level,-21);ring(t+.002,f*2.16,.012,level*.55,-34);
      }
      rub(.184,.076,.41,94,672,.047);
      plank(.29,123,.238);ring(.304,96,.056,.069,-13);
      scrape(.305,.154,.083,510,2330);break;
    case 'corks':case 'handle':{
      // Damp cork against a reed rim dies quickly. The loose handle
      // twists over its binding before knocking against the other side.
      const handle=kind==='handle';
      const taps=handle?[.044,.143,.211]:[.002,.043,.117,.153];
      scrape(0,handle?.221:.139,handle?.156:.083,340,2190);
      for(const t of taps){
        const f=(handle?353:513)+random()*117,level=.077+random()*.062;
        ring(t,f,.009,level,-.13*f);ring(t+.0008,f*1.92,.006,.49*level,-.17*f);
        rub(t,.012,2.6*level,210,2050,.002);
      }
      rub(handle?.117:.08,.054,.26,276,1230,.023);
      drops(handle?.182:.136,.114,6,.071);break;
    }
    case 'basket':
      rub(.006,.08,.24,320,1830,.013);grit(.019,.191,27,.082);
      rub(.096,.028,.37,760,4280);plank(.128,280,.19);break;
    case 'wood':plank(0,241,.77);plank(.028,163,.47);break;
    case 'net':
      rub(.017,.061,.28,210,3040,.026);rub(.085,.086,.36,530,6700,.045);
      drops(.142,.18,33,.094);grit(.089,.096,24,.068);break;
  }
  let peak=0;
  for(let i=0;i<n;i++){
    out[i]*=Math.min(1,(n-i-1)/(rate*.009));
    peak=Math.max(peak,Math.abs(out[i]));
  }
  const scale=peak>.0001?.78/peak:0;
  for(let i=0;i<n;i++)out[i]*=scale;
  return out;
}
