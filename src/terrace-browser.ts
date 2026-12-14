import type {terraceStops} from './worldmap-terraces.ts';

type Stop=ReturnType<typeof terraceStops>[number];
type Adapter={
  matches:(q:string,terms:string)=>boolean;
  query:(q:string)=>void;
  mount:(s:Stop,container:HTMLElement)=>HTMLButtonElement;
  drop:(b:HTMLButtonElement)=>void;
};
export const TERRACES_PER_PAGE=8;

const fold=(s:string)=>s.normalize('NFD').replace(/\p{M}/gu,'').toLowerCase().trim();

/** Large regional lists stay off the DOM until requested. The filters
 * write plain search text so the same route works on keyboard and touch. */
export function terraceBrowser(stops:readonly Stop[],adapter:Adapter){
  const cities=[...new Set(stops.map(s=>s.town))];
  const total=cities.length+' cidades';
  const root=document.createElement('div');
  root.className='map-roof-browser';
  root.hidden=true;
  function group(name:string){
    const el=document.createElement('div');el.className='map-roof-'+name;
    root.appendChild(el);
    return el;
  }
  function key(parent:HTMLElement,id:string,label:string){
    const b=document.createElement('button');
    b.type='button';b.id='worldmap-roof-'+id;b.textContent=label;
    parent.append(b);return b;
  }
  const filters=group('filters'),city=key(filters,'cities',total),jumps=key(filters,'pairs','Com salto');
  const list=group('towns');list.id='worldmap-roof-list';
  list.role='group';list.setAttribute('aria-label','Filtrar terraços por cidade');
  city.setAttribute('aria-controls',list.id);
  const picker=['',...cities].map((value,i)=>{
    const b=key(list,'city-'+i,value||'Todas');
    b.addEventListener('click',()=>choose(value,onlyPairs,city));
    return {value,b};
  });
  const container=group('stops');
  const nav=group('nav'),prev=key(nav,'prev','‹');
  const status=document.createElement('span');status.role='status';nav.appendChild(status);
  const next=key(nav,'next','›');
  prev.setAttribute('aria-label','Terraços anteriores');next.setAttribute('aria-label','Próximos terraços');
  const rows:HTMLButtonElement[]=[];
  let results:readonly Stop[]=[],offset=0,selected='',onlyPairs=false;
  function menu(shown:boolean){
    list.hidden=!shown;city.setAttribute('aria-expanded',String(shown));
  }
  menu(false);
  function choose(town:string,pairs:boolean,back:HTMLButtonElement){
    adapter.query((pairs?'salto':'terraços')+(town?' '+town:''));
    if(!back.hidden)back.focus({preventScroll:true});
  }
  city.onclick=()=>menu(!!list.hidden);
  jumps.onclick=()=>choose(selected,!onlyPairs,jumps);
  function render(){
    for(const row of rows)adapter.drop(row);
    rows.length=0;container.replaceChildren();
    const visible=results.slice(offset,offset+TERRACES_PER_PAGE);
    for(const s of visible)rows.push(adapter.mount(s,container));
    prev.disabled=offset===0;
    next.disabled=offset+visible.length>=results.length;
    status.textContent=results.length?(offset+1)+'–'+(offset+visible.length)+' de '+results.length:'';
    nav.hidden=results.length<=TERRACES_PER_PAGE;
  }
  function page(direction:number){
    if(direction<0?prev.disabled:next.disabled)return;
    offset+=direction*TERRACES_PER_PAGE;
    render();
    rows[0]?.focus({preventScroll:true});
    container.scrollIntoView({block:'start'});
  }
  prev.onclick=()=>page(-1);next.onclick=()=>page(1);
  function filter(q:string){
    menu(false);
    const query=fold(q);
    selected=cities.find(c=>query.split(/\s+/).includes(fold(c)))??'';
    onlyPairs=/\b(salto|dupla|pulo|saltar|pular)s?\b/.test(query);
    // Do not displace a direct address or unrelated nearby result.
    const browsable=/\b(terraco|escada|telhado|laje|salto|dupla|pulo|saltar|pular)s?\b/.test(query)&&!/\d/.test(q);
    filters.hidden=!browsable;
    city.textContent=selected||total;
    city.setAttribute('aria-label','Cidade dos terraços. '+city.textContent);
    jumps.setAttribute('aria-pressed',String(onlyPairs));
    for(const {value,b} of picker){
      b.setAttribute('aria-pressed',String(value===selected));
      b.disabled=onlyPairs&&!stops.some(s=>(!value||s.town===value)&&s.pair);
    }
    jumps.disabled=!stops.some(s=>(!selected||s.town===selected)&&s.pair);
    results=q?stops.filter(s=>adapter.matches(q,s.terms)):[];
    root.dataset.count=String(results.length);
    offset=0;
    render();
    return results.length;
  }
  return {root,filter,first:()=>rows[0]};
}
