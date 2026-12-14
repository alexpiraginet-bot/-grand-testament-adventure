import test from 'node:test';
import assert from 'node:assert/strict';
import {GALILEE} from '../src/galilee-field.ts';
import {galileeRaster,trailPrefix,squares,regionMeasures} from '../src/galilee-atlas.ts';
import {itineraryView,projectMap,type MapView} from '../src/worldmap.ts';
import {galileeRoads} from '../src/galilee-roads.ts';
import {accessTrails} from '../src/galilee-access.ts';
import {terrain} from '../tools/quarter/fixture.ts';
import {GalileeField} from '../src/galilee-field.ts';
import {readFileSync} from 'node:fs';
import type {Vec2} from '../src/missions.ts';

const region=new GalileeField(readFileSync(new URL('../public/'+GALILEE.url,import.meta.url)),terrain);
terrain.extend(region);
const roads=[...galileeRoads(terrain),...accessTrails()];
test('The atlas and the travel guide use the same six playable squares and projected extent',()=>{
  assert.equal(squares.length,6);assert.equal(new Set(squares.map(s=>s.label)).size,6);
  for(const site of squares)assert.ok(terrain.heightAt(site.x,site.z)>0);
  const sheet=galileeRaster(region);
  assert.equal(sheet.byteLength,4*(region.n-1)**2);
  let lake=0,land=0;
  for(let k=0;k<sheet.length;k+=4){
    assert.equal(sheet[k+3],255);
    if(sheet[k+2]>sheet[k])lake++;else land++;
  }
  assert.ok(lake>0&&lake<land);
});
test('Show every bend of a regional trail in landscape, portrait and compact layouts',()=>{
  for(const [width,height] of [[804,507],[332,367],[496,167],[322,156],[1280,665]]){
    const base:MapView={width,height,center:{x:0,z:0},zoom:1,size:region.size,village:true};
    const check=(path:Vec2[])=>{
      const v=itineraryView(base,path[0],path.at(-1)!,path);
      const {screen}=projectMap(v);
      assert.ok(v.zoom>=1&&v.zoom<=base.size/117+.0001);
      for(const q of path){
        const {x,y}=screen(q);
        assert.ok(x>=23.999&&y>=23.999&&x<=width-23.999&&y<=height-23.999);
      }
    };
    for(const {points} of roads)check(points);
    check([{x:10,z:5},{x:11,z:16}]);
    check([{x:0,z:-1000},{x:7100,z:-2020},{x:300,z:0}]);
    check([{x:15340,z:15350},{x:15310,z:15335}]);
  }
});
test('A radar trail retains its clipping segment and avoids duplicating a local route',()=>{
  const line=[{x:0,z:0},{x:18,z:1},{x:-300,z:140},{x:0,z:61}];
  assert.deepEqual(trailPrefix(line,line[0],120),line.slice(0,3));
  assert.equal(trailPrefix(line,line[0],400),line);
});

test('the public figures in the atlas match the actual terrain and road network',()=>{
  const section=regionMeasures(terrain.extent,roads);
  assert.equal(section.km2,943.7184);
  assert.equal(Math.round(section.metres/10),16356);
  assert.equal(roads.length,35);
  assert.equal(regionMeasures(terrain.size,[]).km2*100,section.km2);
  assert.equal(regionMeasures(terrain.size,[]).metres,0);
});
