export function driver(t){
  const canvas=document.querySelector('#c'), keys=new Set();
  const toggle=(code,on)=>{
    if(keys.has(code)===!!on)return;
    if(on)keys.add(code);else keys.delete(code);
    window.dispatchEvent(new KeyboardEvent(on?'keydown':'keyup',{code,key:code.replace('Key','').toLowerCase(),bubbles:true,cancelable:true}));
  };
  const frame=()=>new Promise(r=>requestAnimationFrame(r));
  return {frame,
    move(d,r){toggle('ShiftLeft',r);toggle('KeyS',d==='S');toggle('KeyW',d==='W');},
    look(yaw,pitch){
      canvas.dispatchEvent(new MouseEvent('mousedown',{button:0,bubbles:true}));
      const e=new MouseEvent('mousemove',{buttons:1,bubbles:true});
      Object.defineProperties(e,{movementX:{value:yaw/.0021},movementY:{value:pitch/.0015}});
      window.dispatchEvent(e);window.dispatchEvent(new MouseEvent('mouseup',{button:0,bubbles:true}));
    },
    async act(){toggle('KeyE',true);toggle('KeyE',false);await frame();},
    async resume(){
      for(let i=0;i<8&&!document.querySelector('#travel').open;i++)await frame();
      if(!document.querySelector('#travel').open||document.getElementById('travel-title').textContent!=='Portão leste')throw Error('travel menu');
      document.getElementById('resume').click();await frame();await frame();
    },
  }
}
