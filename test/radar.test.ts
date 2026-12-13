import assert from 'node:assert/strict';
import {test} from 'node:test';
import {drawRadarMarks,radarCaption,radarFrame,routeDots} from '../src/radar.ts';

const middle={x:150,y:150};
const sizes=[70,72,84,106,142]; // canvas content widths, without the CSS border
const distance=(a:typeof middle,b:typeof middle)=>Math.hypot(b.x-a.x,b.y-a.y);

test('a distant objective stays on its bearing around the north badge and inside the visible circle',()=>{
  for(const width of sizes){
    for(let i=0;i<1440;i++){
      const a=i*Math.PI/720,x=Math.cos(a),y=Math.sin(a);
      const {goal,north,player}=radarFrame(300,width,{x:150+900*x,y:150+900*y});
      assert.ok(goal&&!goal.near);
      const dx=goal.x-150,dy=goal.y-150;
      assert.ok(Math.abs(dx*y-dy*x)<1e-9&&dx*x+dy*y>0);
      assert.ok(distance(north,goal)>=north.r+goal.r-1e-8);
      assert.ok(distance(player,goal)>=player.r+goal.r);
      assert.ok(distance(player,goal)+goal.r<=147+1e-8);
    }
  }
});

test('a destination under the player becomes a bearing arc, with no false direction at arrival',()=>{
  assert.equal(radarFrame(300,142,null).goal,null);
  for(const width of sizes){
    const arrival=radarFrame(300,width,middle).goal;
    assert.ok(arrival?.near);
    assert.equal(arrival.bearing,null);
    for(const [dx,dy] of [[0,-10],[3,5],[-8,0],[-9,-12]]){
      const {goal}=radarFrame(300,width,{x:150+dx,y:150+dy});
      assert.ok(goal?.near);
      assert.equal(goal.bearing,Math.atan2(dy,dx));
    }
    const actual={x:100,y:190};
    const {goal}=radarFrame(300,width,actual);
    assert.ok(goal&&!goal.near);
    assert.ok(distance(goal,actual)<1e-8);
  }
});

test('dot spacing survives bends and long off-screen legs, and reserved markers win',()=>{
  const path=[{x:-990,y:130},{x:110,y:130},{x:110,y:130},{x:110,y:999}];
  const guard=[{x:110,y:185,r:18}];
  const expected=[];
  for(let at=0;at<1969;at+=13){
    const p=at<1100?{x:-990+at,y:130,r:5}:{x:110,y:130+at-1100,r:5};
    if(distance(middle,p)<=144&&distance(p,guard[0])>=23)expected.push(p);
  }
  assert.deepEqual(routeDots(150,path,guard),expected);
  assert.deepEqual(routeDots(150,[],guard),[]);
  assert.deepEqual(routeDots(150,[{x:3,y:0},{x:3,y:290}],[]),[]);
});

test('shore and city captions clear the compass, player, destination and circular crop',()=>{
  const px=(x:number,z:number)=>({x:150+x*150/58,y:150+z*150/58});
  // The boat and bakery approach in the real level. The authored shore
  // description is too long for the cropped strip below north.
  const shore=px(-12-21.402,335-371.493);
  const {north,player,goal}=radarFrame(300,142,px(24.36-21.402,356.142-371.493));
  const occupied=[north,player,goal!,{...shore,r:9}];
  assert.equal(radarCaption(150,shore,293,32,occupied,[]),null);
  const short=radarCaption(150,shore,104,32,occupied,[]);
  assert.ok(short);
  const city=px(8.87,-40.656);
  const full=radarCaption(150,city,138,32,[north,player,{...city,r:9}],[]);
  assert.ok(full);
  for(const label of [short,full]){
    const {x,y,w,h}=label;
    for(const dx of [-w/2,w/2])for(const dy of [-h/2,h/2]){
      assert.ok(distance(middle,{x:x+dx,y:y+dy})<=145);
    }
    for(const p of [north,player]){
      assert.ok(Math.hypot(Math.max(0,Math.abs(x-p.x)-w/2),Math.max(0,Math.abs(y-p.y)-h/2))>=p.r+2);
    }
  }
  const second=radarCaption(150,shore,104,32,occupied,[short]);
  assert.ok(!second||Math.abs(short.x-second.x)>=108||Math.abs(short.y-second.y)>=36);
});

test('only editorial discoveries may shorten their names, and tiny touch radars use symbols',()=>{
  const text=(name:string,source:boolean,clientWidth:number)=>{
    const labels:string[]=[];
    const ctx={
      canvas:{width:300,clientWidth},
      save(){},restore(){},beginPath(){},moveTo(){},lineTo(){},closePath(){},stroke(){},fill(){},
      rect(){},roundRect(){},fillText(t:string){labels.push(t);},measureText(t:string){return {width:t.length*11};},
    } as unknown as CanvasRenderingContext2D;
    drawRadarMarks(ctx,[{x:64,y:56,name,source}],[],[],null,false,0);
    return labels;
  };
  assert.deepEqual(text('Margem do mar da Galileia',false,142),['Margem']);
  assert.deepEqual(text('Margem do mar da Galileia',true,142),[]);
  assert.deepEqual(text('Margem do mar da Galileia',false,84),[]);
});
