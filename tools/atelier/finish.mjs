// Offline material authoring on the 3D surface. The point coordinates
// are pre-rig, measured from each generated scan, in fractions of height.
import sharp from 'sharp';
import path from 'node:path';
import fs from 'node:fs/promises';
const clamp=x=>Math.max(0,Math.min(1,x));
function ramp(a,b,x){
  const p=clamp((x-a)/(b-a));return p*p*(3-2*p);
}
const mirror=x=>Math.abs(1-(x-2*Math.floor(x/2)));

export async function surface(root,who){
  const rope=who.startsWith('cordoeiro'),weaver=who.startsWith('tecela');
  const scribe=who.startsWith('escriba'),merchant=who.startsWith('viajante');
  const grower=who.startsWith('hortela'),elder=who.startsWith('anciao');
  const potter=who.startsWith('oleiro'),male=potter||rope||scribe||merchant||elder||who.startsWith('pescador');
  const seller=who.startsWith('feirante');
  const image=path.join(root,'sources/orig',who.split('-')[0]+'-rosto.png');
  const {data,info:{width:w,height:h}}=await sharp(image).removeAlpha().raw().toBuffer({resolveWithObject:true});
  function fibre(s,t){
    // A swatch from the hair, sampled on the local tangent plane.
    const x=mirror(s),y=mirror(t);
    if(scribe||merchant||grower||elder){
      const u=scribe?479+x*232:merchant?540+x*192:elder?209+x*98:414+x*49;
      const v=scribe?56+y*70:merchant?42+y*107:elder?264+y*103:213+y*90;
      return data[3*(Math.floor(u)+w*Math.floor(v))+1];
    }
    if(rope||weaver){
      const sx=rope?491+x*189:526+113*x,sy=rope?32+y*114:117+46*y;
      return data[3*(Math.floor(sx)+w*Math.floor(sy))+1];
    }
    const i=((seller?913+83*x:potter?530+167*x:male?1283+135*x:272+93*x+130*(1-y))|0)+w*((seller?345+94*y:potter?1008+64*y:male?186+246*y:227+191*y)|0);
    return data[3*i+1];
  }
  function finish(x,y,z,rgb){
    let [r,g,b]=rgb;
    const a=Math.abs(x-(weaver?-.002:grower||elder?.00745:male?.006:.004));
    const phase=839.1*x+124.13*y+571.4*z;
    const noise=Math.sin(phase+2.5*Math.cos(phase*.271))*.51+.49*Math.cos(371.71*y+Math.sin(phase*.153));
    let hair=0,beard=0;
    // Colour selection, with geometric corrections for sideburns and the
    // geometric seam between ear and cheek.
    if(elder){
      const bright=ramp(.851,.879,y)*ramp(.912,.882,y+.004*noise)*ramp(.028,.054,z)*ramp(.019,.034,a);
      const scalp=ramp(.916,.953,y)*ramp(1.43,1.13,(r+1)/(g+1))*ramp(86,166,g);
      const jaw=ramp(.891,.862,y)*ramp(.811,.831,y)*ramp(.016,.043,z);
      beard=Math.max(bright,jaw);
      const cheek=ramp(.016,.028,a)*ramp(.890,.909,y+.003*noise)*ramp(.953,.937,y)*ramp(.029,.054,z)*ramp(.052,.039,a);
      const tan=(1+.064*noise)*(.79+.23*ramp(.041,.066,z));
      const blend=cheek*Math.max(ramp(134,70,r),ramp(1.53,1.18,r/(g+1))*.84);
      r+=(163*tan-r)*blend;g+=(107*tan-g)*blend;b+=(78*tan-b)*blend;
      hair=Math.max(.63*beard,.7*scalp*(1-blend),ramp(.973,.99,y)*.82);
    }else if(grower){
      const jaw=ramp(.844,.866,y)*ramp(.916,.892,y)*ramp(.048,.068,z)*ramp(.014,.023,a);
      const tint=jaw*Math.max(ramp(151,85,r),ramp(65,33,g),ramp(-22,8,b-r));
      const tan=(1+.047*noise)*(.67+.33*ramp(.060,.096,z));
      r+=(172*tan-r)*tint;g+=(109*tan-g)*tint;b+=(72*tan-b)*tint;
      const temple=ramp(.024,.033,a)*ramp(.042,.035,a)*ramp(.852,.874,y)*ramp(.945,.926,y)*ramp(.062,.085,z);
      const blend=temple*Math.max(ramp(151,90,r),ramp(1.48,1.16,r/(g+1)));
      const shade=(1+.043*noise)*(.77+.23*ramp(.077,.096,z));
      r+=(177*shade-r)*blend;g+=(116*shade-g)*blend;b+=(79*shade-b)*blend;
      hair=ramp(.884,.932,y)*ramp(1.8,1.25,r/(g+1))*ramp(104,54,r)*(1-blend);
    }else if(merchant){
      const side=ramp(.022,.038,a)*ramp(.861,.876,y)*ramp(.916,.891,y)*ramp(.012,.037,z);
      const stubble=ramp(.881,.861,y)*ramp(.843,.862,y)*ramp(.017,.047,z);
      beard=Math.max(side,stubble);
      const stray=ramp(.861,.878,y)*ramp(.908,.892,y)*ramp(.023,.034,a)*ramp(.008,.027,z);
      const repair=stray*Math.max(ramp(-10,6,b-r),ramp(72,120,g));
      r+=(61+5*noise-r)*repair;g+=(42+4*noise-g)*repair;b+=(34+3*noise-b)*repair;
      const cheek=ramp(.025,.035,a)*ramp(.897,.915,y)*ramp(.962,.939,y)*ramp(.018,.044,z);
      const blend=cheek*Math.max(ramp(106,57,r),ramp(1.44,1.18,r/(g+1)));
      const tan=(1+.04*noise)*(.78+.22*ramp(.031,.062,z));
      r+=(134*tan-r)*blend;g+=(85*tan-g)*blend;b+=(67*tan-b)*blend;
      hair=Math.max(.72*beard,ramp(.914,.938,y)*ramp(1.63,1.25,r/(g+1))*ramp(117,61,r),ramp(.959,.976,y));
    }else if(scribe){
      const edge=ramp(.850,.867,y)*ramp(.948,.921,y)*ramp(.03,.064,z);
      const skin=ramp(.023,.035,a)*ramp(.050,.04,a)*edge*Math.max(ramp(135,65,r),ramp(1.42,1.12,r/(g+1)));
      const tan=(1+.055*noise)*(.72+.28*ramp(.049,.081,z));
      r+=(169*tan-r)*skin;g+=(111*tan-g)*skin;b+=(83*tan-b)*skin;
      const border=ramp(.87,.92,y)*ramp(1.62,1.24,r/(g+1))*ramp(118,66,r);
      hair=Math.max(border*(1-skin),ramp(.968,.981,y));
    }else if(rope){
      const jaw=ramp(.893,.876,y)*ramp(.842,.864,y)*ramp(.014,.039,z);
      const sideburns=ramp(.023,.041,a)*ramp(.851,.87,y)*ramp(.917,.893,y)*ramp(.001,.012,z);
      // A near-profile projection can look past the jaw. Reconstruct
      // the sideburn there from the same photographed curls as the crown.
      const blue=ramp(-8,10,b-r);
      const edge=ramp(.004,.02,z)*ramp(.923,.907,y)*ramp(.843,.863,y)*ramp(.018,.030,a);
      const pale=ramp(1.45,1.02,(r+1)/(g+1));
      const brow=ramp(.902,.916,y)*ramp(.961,.939,y)*ramp(.012,.033,z)*ramp(.021,.031,a);
      const temple=Math.max(blue,ramp(1.31,1.14,r/(g+1))*ramp(54,94,r))*brow;
      r+=(155+5*noise-r)*temple;g+=(95+3*noise-g)*temple;b+=(64+2*noise-b)*temple;
      beard=Math.max(Math.max(jaw,sideburns)*ramp(166,101,r),edge*Math.max(blue,pale));
      const scalp=Math.max(ramp(.961,.976,y),ramp(.918,.932,y)*ramp(.022,.006,z));
      const whiskers=ramp(.852,.877,y)*ramp(.923,.896,y)*ramp(.022,.036,a)*ramp(.004,.022,z)*ramp(.048,.032,z);
      hair=Math.max(beard*.88,ramp(.894,.932,y)*ramp(110,52,r)*(1-temple),blue*edge,scalp*.95,whiskers*.93);
    }else if(weaver){
      const edge=ramp(.846,.872,y)*ramp(.939,.917,y)*ramp(.004,.018,z);
      // Suppress the old lateral eyelids and eyebrows beyond the newly
      // registered skin, leaving the ears and cloth above them intact.
      const mask=ramp(.023,.032,a)*ramp(.047,.040,a);
      const skin=mask*edge*Math.max(ramp(147,98,r),ramp(1.59,1.24,r/(g+1)));
      const shade=(1+.044*noise)*(.76+.24*ramp(.017,.047,z));
      r+=(165*shade-r)*skin;g+=(110*shade-g)*skin;b+=(80*shade-b)*skin;
      hair=ramp(.868,.91,y)*ramp(.993,.962,y)*ramp(107,51,r)*ramp(1.7,1.3,r/(g+1))*(1-skin);
    }else if(potter){
      const under=ramp(.922,.9,y)*ramp(.829,.86,y)*ramp(.015,.042,z);
      beard=under*Math.max(ramp(.02,.034,a),ramp(.896,.88,y));
      hair=beard*.75;
    }else if(male){

      const band=.901+.011*Math.sin(112*z+x*17);
      const stubble=ramp(.046,.058,z)*ramp(.036,.031,y-.872)*ramp(.839,.86,y)*ramp(.015,.039,a);
      const short=ramp(.066,.052,z)*ramp(.856,.868,y)*ramp(.886,.864,y);
      const jaw=ramp(.850,.868,y)*ramp(.917,.896,y)*ramp(.019,.032,a)*ramp(.052,.066,z);
      beard=Math.max(stubble*ramp(band+.007,band-.004,y),short*ramp(.012,.036,z),jaw);
      const top=ramp(.943,.986,y);
      const sides=ramp(.904,.926,y)*ramp(.040,.005,z);
      const select=ramp(.850,.875,y)*ramp(1.75,1.23,r/(g+1))*ramp(135,88,g);
      hair=Math.max(select,top,sides,beard);
      if(a>.03&&y<.915&&z>.049){
        const sk=ramp(.031,.041,a)*ramp(.897,.911,y)*ramp(.073,.086,z);
        if(sk>0&&r<96&&r>g+16){r+=sk*27;g+=sk*16;b+=sk*9;}
      }
    }else if(seller){
      const mask=ramp(.851,.91,y)*ramp(.987,.954,y);
      hair=mask*ramp(110,54,r)*ramp(1.74,1.53,r/(g+1));
      // Knit the scanned temple into the new face at either side.
      if(a<.044&&z>.07&&y<.94&&y>.856){
        const skin=ramp(.944,.92,y)*ramp(.042,.037,a)*ramp(.067,.084,z);
        const f=skin*ramp(113,48,r);
        r+=(166-r)*f;g+=(107-g)*f;b+=(78-b)*f;hair*=1-skin;
      }
    }else{
      // Keep the linen hood free of hair even where it folds behind the ear.
      const forehead=ramp(.858,.914,y)*ramp(-.033,.012,z);
      const pupil=ramp(.835,.875,y)*ramp(-.028,-.002,z)*ramp(.049,.037,a);
      const skin=pupil*ramp(.924,.906,y);
      if(skin>.001){
        const filter=skin*Math.max(ramp(95,43,r),ramp(57,24,g),ramp(109,61,r-g+g*.85));
        const shade=1+.04*noise;
        r+=(167*shade-r)*filter;g+=(113*shade-g)*filter;b+=(81*shade-b)*filter;
      }
      hair=ramp(134,81,r)*ramp(1.72,1.4,r/(g+1))*forehead;
    }
    if(hair>.001){
      const j=male?.017:.027;
      const strand=fibre((x+.35*z)/j+.19*Math.sin(y*66),y/(1.42*j)+z*5.4+.051*Math.sin(phase*.25));
      const strand2=fibre((z-.45*x)/j+2.8*y+.21*Math.sin(x*81),.55*y/j-.09*Math.cos(z*97));
      const fr=ramp(.02,.049,a);
      const k=strand+(strand2-strand)*fr;
      const value=elder?Math.max(122,Math.min(232,178+(k-160)*.92+noise*5)):scribe?Math.max(20,Math.min(76,k*.61+9+noise*7)):rope||merchant?Math.min(86,Math.max(19,k*.68+13+noise*5+beard*7)):
        Math.max(20,Math.min(194,(k-40)*.87+38+noise*4+(g-49)*.19+beard*10));
      const amount=rope?Math.max(.89*hair,ramp(-12,10,b-r)*hair):.86*hair;
      r+=(value*1.044+6-r)*amount;g+=(value+1-g)*amount;b+=(value*.988-b)*amount;
    }
    // Artist-directed fine-grained rough linen / skin response. Continuous
    // noise in object space across even the smallest disconnected UV chart.
    const fabric=(seller||weaver?ramp(.83,.787,y)*ramp(1.65,1.24,r/(g+1)):male?ramp(.832,.800,y):ramp(.810,.783,y)*ramp(1.48,2.11,r/(g+1)))*ramp(.84,.80,y)*ramp(male?.30:.112,male?.345:.148,y)*ramp(.175,.142,Math.abs(x));
    const weave=Math.sin(2350*x+552*z+2*Math.sin(y*98))*Math.cos(2138*y+318*z);
    const value=1+noise*.019+fabric*(weave*.032+Math.sin(2152*y+917*z+31*x)*.023);
    rgb[0]=r*value;rgb[1]=g*value;rgb[2]=b*value;
  }
  return finish;
}

// Bake a new diffuse UV map on the physically based clothing and hair.
// Pad the islands into unused texels before compression or mip filtering.
export async function finishBody(body,mat,paint,raster,dir){
  const {data,info:{width:w,height:h}}=await sharp(mat.getBaseColorTexture().getImage()).removeAlpha().raw().toBuffer({resolveWithObject:true});
  if(w!==h)throw Error('Expected a square surface atlas');
  const {idx,pos,uv}=body;
  const inputs=new Float32Array(idx.length*5);
  idx.forEach((j,i)=>{
    inputs[5*i]=uv[2*j];inputs[5*i+1]=uv[2*j+1];
    for(let c=0;c<3;c++)inputs[5*i+2+c]=pos[3*j+c];
  });
  const rgb=[0,0,0],coverage=new Uint8Array(w*h);
  raster(w,inputs,5,(i,x,y,z)=>{
    const k=i*3;
    if(coverage[i])return;
    coverage[i]=1;rgb[0]=data[k];rgb[1]=data[k+1];rgb[2]=data[k+2];
    paint(x,y,z,rgb);
    for(let c=0;c<3;c++)data[k+c]=Math.max(0,Math.min(255,Math.round(rgb[c])));
  });
  for(let gap=1;gap<=4;gap++){
    for(let i=0;i<w*h;i++){
      if(coverage[i])continue;
      for(const step of [1,-1,w,-w]){
        const j=i+step;
        if(coverage[j]===gap){
          coverage[i]=gap+1;
          data[3*i]=data[3*j];data[3*i+1]=data[3*j+1];data[3*i+2]=data[3*j+2];break;
        }
      }
    }
  }
  const bytes=await sharp(data,{raw:{width:w,height:h,channels:3}}).png({compressionLevel:1}).toBuffer();
  await fs.writeFile(path.join(dir,'body.png'),bytes);
  mat.getBaseColorTexture().setImage(bytes);
}
