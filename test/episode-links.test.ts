import { test } from "node:test";
import assert from "node:assert/strict";
import { chapterHref } from "../src/episode-links.ts";
import { LocalSaveStore, recordMission } from "../src/save.ts";

test("return travel preserves the installed frame transport only on the app origin",()=>{
  const from={hostname:"cafarnaum.example",hash:"#nr=auto.shared",search:"?debug&probe&gl=1&q=low&episodios=1&region=galilee&token=secret"};
  for (const hash of ["#nr=auto.shared","#view=auto.native","#nr=1080.shared"]) {
    const link=chapterHref("templo",{...from,hash});
    assert.equal(link,"./templo.html?gl=1&q=low&region=galilee&debug=&probe="+hash);
    assert.equal(chapterHref("episodios",{...from,hash}),"./index.html?gl=1&q=low&region=galilee&debug=&probe=&episodios=1"+hash);
  }
  for (const hostname of ["localhost","127.0.0.1","example.com"]) {
    assert.equal(chapterHref("galileia",{...from,hostname}),"./index.html?gl=1&q=low&region=galilee&debug=");
    assert.equal(chapterHref("templo",{hostname,hash:"#nr=1440."+"a".repeat(48),search:"?next=https://example.org&tm=a/b"}),"./templo.html");
  }
});

test("completing the Temple does not replace a Galilee position, nickname or campaign",()=>{
  const fields=new Map<string,string>([["gta:nick","viajante"]]);
  const store=new LocalSaveStore({getItem:k=>fields.get(k)??null,setItem:(k,v)=>fields.set(k,v),removeItem:k=>fields.delete(k)});
  const s=recordMission(store.load(1),"mc-pescadores",0,4,2);
  s.current={episode:"mc-pescadores",mission:1,pos:{x:7,z:-86},heading:4};
  assert.ok(store.write(s));
  const fresh=store.load(3);
  assert.ok(store.ensureProfile(fresh));
  assert.ok(store.write(recordMission(fresh,"mt-templo",3,4,4)));
  const after=store.load(5);
  assert.deepEqual(after.current,s.current);
  assert.deepEqual(after.episodes["mc-pescadores"],s.episodes["mc-pescadores"]);
  assert.equal(after.episodes["mt-templo"].completions,1);
  assert.equal(fields.get("gta:nick"),"viajante");
});
