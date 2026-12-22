import type {VillageTasks} from './oficios.ts';

export const DESTINATIONS={
  grains:'Banca de grãos',well:'Poço',mill:'Moinho',oven:'Forno',chicken:'Galinha',donkey:'Jumento',
  delivery:'Entrega',potter:'Olaria',fruit:'Banca de frutas',bakery:'Padaria',worktable:'Mesa de artesanato',
  pier:'Cais',mat:'Esteira',lamp:'Lamparina',
} as const;

type Sheet=ReturnType<VillageTasks['snapshot']>;
const outcomes={
  bread:'Você moeu os grãos e assou seu próprio pão.',
  yard:'A galinha recebeu grãos e o jumento bebeu água.',
  market:'Você entregou o jarro, comprou figos e deu um presente.',
  table:'Você pegou uma peça e a acomodou na mesa.',
  lake:'Você recolheu a rede no melhor momento.',
  evening:'Você iluminou uma casa depois de anoitecer.',
} as const;

export function taskPanel(sheet:Sheet,icon:(name:string)=>string){
  const cards=sheet.cards.map(({id,title,count,total,next,icon:name})=>{
    const action=next?.place;
    const label=action?DESTINATIONS[action]:'';
    const sub=next?.tip??outcomes[id];
    const status=count+' de '+total+' etapas';
    const start=action?'<button type="button" data-place="'+action+'" aria-label="'+title+'. '+status+'. '+sub+' Marcar “'+label+'” no mapa.">':'<div>';
    const meter='<span class="task-meter" role="img" aria-label="'+status+'">'+
      Array.from({length:total},(_,i)=>'<i'+(i<count?' class="is-done"':'')+'></i>').join('')+'</span>';
    const foot=action?icon('pin')+label:
      next?icon('grain')+'Em preparo':'<svg aria-hidden="true" viewBox="0 0 24 24"><path d="M4 12l5 5L20 6"/></svg>Concluído';
    return '<li data-task="'+id+'"'+(!next?' class="is-complete"':'')+'>'+start+
      '<span class="task-emblem">'+icon(name)+'</span>'+
      '<span class="task-progress">'+meter+'<small aria-hidden="true">'+count+' / '+total+'</small></span>'+
      '<strong>'+title+'</strong><span class="task-hint">'+sub+'</span>'+
      '<span class="task-destination">'+foot+(action?icon('next'):'')+'</span>'+
      (action?'</button>':'</div>')+'</li>';
  }).join('');
  const finished=sheet.complete===sheet.total;
  return '<div class="folio-heading tasks-heading"><div><h2 id="journal-title">Ofícios da vila</h2><p>'+
    (finished?'Você concluiu todos os ofícios de Cafarnaum.':'Escolha uma atividade para traçar a rota até a próxima etapa.')+
    '</p></div><span role="status" aria-label="'+sheet.complete+' de '+sheet.total+' ofícios concluídos">'+
    sheet.complete+' de '+sheet.total+'</span></div>'+
    (sheet.local?'':'<p role="status" class="tasks-ephemeral">Nesta visita, os ofícios ficam só na memória do jogo.</p>')+
    '<ul class="task-grid" aria-label="Atividades opcionais">'+cards+'</ul>';
}
