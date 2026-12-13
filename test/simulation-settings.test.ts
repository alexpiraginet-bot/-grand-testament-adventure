import {test} from 'node:test';
import assert from 'node:assert/strict';
import {ACTIVITY,activityProfile,parseDensity} from '../src/simulation-settings.ts';
import {sanitisePreferences} from '../src/preferences.ts';
import {DebrisField} from '../src/handwork-fracture.ts';
import {collideFragments,core} from '../src/shard-contact.ts';

test('density follows graphics only for automatic desktop settings and rejects inherited or malformed keys',()=>{
  for(const raw of [undefined,null,-1,true,{},'__proto__','toString','maximum','light\0'])
    assert.equal(parseDensity(raw),'auto');
  assert.equal(activityProfile('auto',true,'ultra'),'max');
  assert.equal(activityProfile('auto',true,'high'),'auto');
  assert.equal(activityProfile('light',true,'ultra'),'light');
  assert.equal(activityProfile('max',false,'low'),'auto');
  assert.equal(sanitisePreferences({}).clayContacts,true);
  for(const key of Object.keys(ACTIVITY)){
    const p=sanitisePreferences({density:key,clayContacts:false});
    assert.equal(p.clayContacts,false);assert.equal(p.density,key);
  }
});
test('contact of different clay pieces conserves linear momentum and dissipates energy',()=>{
  const field=new DebrisField(()=>0,()=>true);
  field.split('jar',{x:0,y:0,z:0,id:21,yaw:0,vx:0,vz:0},4.98);
  const [a,b]=field.breaks[0].parts;
  const m=core(a.shape).mass,n=core(b.shape).mass;
  assert.ok(Math.abs(m-n)>.0001);
  Object.assign(a,{x:0,y:1,z:0,vx:1.5,vy:-.4,vz:.2});
  Object.assign(b,{x:.013,y:1,z:0,vx:-.9,vy:.2,vz:-.6});
  const momentum=()=>[m*a.vx+n*b.vx,m*a.vy+n*b.vy,m*a.vz+n*b.vz];
  const energy=()=>m*(a.vx**2+a.vy**2+a.vz**2)+n*(b.vx**2+b.vy**2+b.vz**2);
  const before=energy(),p=momentum();
  assert.ok(collideFragments(a,b));
  assert.ok(energy()<before);
  assert.ok(momentum().every((v,i)=>Math.abs(v-p[i])<1e-10));
  assert.ok(!collideFragments(a,b));
  a.sleep=b.sleep=true;assert.ok(!collideFragments(a,b));
  assert.ok(!collideFragments(a,a));
});
