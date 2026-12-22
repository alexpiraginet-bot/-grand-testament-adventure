// Exercise the same visible controls a player uses. #credbtn and #soundbtn
// are internal dispatch targets and must not be clicked directly by QA.
import assert from 'node:assert/strict';

async function activate(button,input){
  if(input==='keyboard'){
    await button.focus();
    await button.press('Enter');
  }else if(input==='touch')await button.tap();
  else await button.click();
}

export async function openJournal(page,section='journey',input='mouse'){
  await activate(page.locator('#pausebtn'),input);
  const journal=page.locator('#journal[open]');
  await journal.locator('[data-page="journey"][aria-pressed="true"]').waitFor({state:'visible'});
  if(section!=='journey'){
    await activate(journal.locator('[data-page="'+section+'"]'),input);
    await journal.locator('[data-page="'+section+'"][aria-pressed="true"]').waitFor({state:'visible'});
  }
  return journal;
}

export async function openCommunity(page,input){
  const journal=await openJournal(page,'journey',input);
  const button=journal.locator('[data-do="community"]');
  assert.equal((await button.innerText()).trim(),'Colabore');
  await activate(button,input);
  await page.locator('#feedback[open]').waitFor({state:'visible'});
}

export async function openCredits(page,input){
  const journal=await openJournal(page,'journey',input);
  await activate(journal.locator('[data-do="credits"]'),input);
  await page.locator('#credits').waitFor({state:'visible'});
}

export async function checkGuide(page,expected,input){
  const body=page.locator('#hud .journey-body');
  assert.equal(await body.textContent(),expected);
  if(input==='touch'){
    // The compact mobile HUD puts extended guidance in the pause menu.
    const journal=await openJournal(page,'journey',input);
    const text=journal.locator('#guide-copy');
    assert.ok(await text.isVisible(),'journey guidance is visible in the mobile pause menu');
    assert.equal(await text.textContent(),expected);
    await activate(journal.locator('.journal-bottom [data-do="close"]'),input);
    await journal.waitFor({state:'hidden'});
  }else assert.ok(await body.isVisible(),'desktop HUD shows journey guidance');
}

export const gamePanels=[
  {name:'credits',open:openCredits,close:'#credclose',dialog:'#credits'},
  {name:'map',open:(page,input)=>activate(page.locator('#mapbtn'),input),close:'#worldmap-close',dialog:'#worldmap'},
  {name:'feedback',open:openCommunity,close:'#feedback-close',dialog:'#feedback'},
];

export async function checkSoundControl(page,{input,enabled=true,toggle=false}={}){
  const journal=await openJournal(page,'settings',input);
  const sound=journal.locator('[data-pref="sound"][role="switch"]');
  await sound.scrollIntoViewIfNeeded();
  assert.ok(await sound.isVisible(),'sound setting is visible');
  assert.equal(await sound.isEnabled(),enabled,'sound availability matches device capabilities');
  assert.equal((await sound.locator('..').innerText()).trim(),enabled?'Som do jogo':'Som indisponível');
  const before=await sound.isChecked();
  if(toggle)await activate(sound,input);
  const checked=await sound.isChecked();
  assert.equal(checked,toggle?!before:before,'sound setting responds to input');
  assert.equal(await page.locator('#soundbtn').getAttribute('aria-pressed'),String(checked),'switch and game mute state match');
  await activate(journal.locator('.journal-bottom [data-do="close"]'),input);
  await journal.waitFor({state:'hidden'});
  return checked;
}
