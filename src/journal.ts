import type {JourneyView} from './galilee-journey.ts';
import {PERIOD_LABEL,type Household} from './household.ts';
import {defaults,storePreferences,WINDOWS_HEIGHT,type Preferences} from './preferences.ts';
import type {localDisplay} from './neural-display.ts';
import type {VillageTasks} from './oficios.ts';
import {ACTIVITY,activityKeys,activityProfile} from './simulation-settings.ts';
import {debrisHz} from './handwork-fracture.ts';
import {activeGamepadFaces,gamepadHelp} from './gamepad.ts';
import './journal.css';

export type Section='journey'|'bag'|'tasks'|'controls'|'settings';
type Hooks={
  prefs:Preferences;tasks:VillageTasks;home:Household;touch:boolean;quality:string;fx:string;backend:string;desktop:boolean;
  regional:boolean;regionalDefault:boolean;variableResolution:boolean;neural:ReturnType<typeof localDisplay>|null;fullScreen:(()=>void)|null;
  expedition:()=>JourneyView|null;travel:(mode:'start'|'pause')=>boolean;aboard:()=>boolean;visitSaved:()=>boolean;
  village:()=>{total:number;travellers:number;near:number;limit:number;range:number;houses:number;pieces:number;tables:number};
  playing:()=>boolean;free:()=>boolean;discoveries:()=>[number,number];paused:(on:boolean)=>void;
  screen:()=>string;save:()=>void;photo:()=>void;apply:()=>void;canOpen:()=>boolean;
  route:(kind:string)=>void;guide:()=>string;recover?:()=>void;
};
export const icon=(id:string)=>'<svg aria-hidden="true"><use href="#i-'+id+'"/></svg>';
const $=(id:string)=>document.getElementById(id)!;
const button=(id:string,glyph:string,title:string,extra='')=>'<button type="button" data-do="'+id+'" '+extra+'>'+icon(glyph)+title+'</button>';
const select=(title:string,k:string,v:string,values:string[][],help:string,disabled=false)=>
  '<label class="line-setting"><span>'+title+'<small>'+help+'</small></span><select data-pref="'+k+'" '+(disabled?'disabled':'')+'>'+
    values.map(([a,b])=>'<option value="'+a+'" '+(a===v?'selected':'')+'>'+b+'</option>').join('')+'</select></label>';
const check=(title:string,k:string,on:boolean,disabled=false)=>'<label class="line-setting"><span>'+title+'</span><input data-pref="'+k+'" type="checkbox" role="switch" '+(on?'checked':'')+' '+(disabled?'disabled':'')+'></label>';
const slider=(title:string,k:string,n:number,lo:number,hi:number)=>'<label class="line-setting"><span>'+title+'</span><div><input data-pref="'+k+'" type="range" min="'+lo+'" max="'+hi+'" step="5" value="'+n+'"><output>'+n+'%</output></div></label>';
const pages:Record<Section,[string,string]>={journey:['note','Jornada'],bag:['bag','Bolsa'],tasks:['craft','Ofícios'],controls:['pad','Controles'],settings:['settings','Ajustes']};

// Identical route ids in rows and in the map. Quantities come from the
// active save each time, including deliveries and jobs in progress.
function backpack(h:Hooks){
  const {bag,trade,job}=h.home;
  const list=[
    ['wheat','Grãos',bag.grain,'Banca de grãos','grains','Moer no moinho','mill','#e9b05b'],
    ['water','Água',bag.water,'Poço da vila','well','Assar no forno','oven','#77cbf9'],
    ['flour','Farinha',bag.flour,'Moinho','mill','Assar no forno','oven','#e7ddc8'],
    ['bread','Pão',bag.bread,'Forno a lenha','oven','Comer na esteira','mat','#f5965f'],
    ['figs','Figos',trade.figs,'Banca de frutas','fruit','Dar à padeira','bakery','#e095d4'],
    ['coin','Moedas',trade.coins,'Oficina de cerâmica','potter','Comprar figos','fruit','#f4ce6b']
  ] as const;
  const deliver=trade.destination>=0;
  return '<div class="folio-heading inventory-heading"><div><h2 id="journal-title">Inventário</h2><p>Escolha um item para traçar a rota.</p></div>'+
    '<div class="segmented" role="group" aria-label="Tipo de destino"><button data-usage="find" aria-pressed="true">Obter</button><button data-usage="use" aria-pressed="false">Usar</button></div></div>'+
    '<div class="items">'+list.map(([file,title,count,source,to,usage,where,tint])=>
      '<button type="button" style="--tint:'+tint+'" data-place="'+to+'" data-origin="'+to+'" data-use="'+where+'">'+
        '<img draggable="false" width="160" height="160" alt="" src="'+import.meta.env.BASE_URL+'inventory/'+file+'.webp"/>'+
        '<b class="quantity" aria-label="Quantidade '+count+'"><i>×</i>'+count+'</b>'+
        '<span>'+title+'</span><small data-find="'+source+'" data-use="'+usage+'">'+source+'</small>'+icon('pin')+'</button>').join('')+
    '</div><div class="ledger work-card">'+icon('jar')+'<div><strong>'+(deliver?'Entrega em andamento':'Encomenda do oleiro')+'</strong><p>'+
    (deliver?'Leve o jarro à banca marcada para receber duas moedas.':'Entregue um jarro e ganhe duas moedas.')+
    '</p></div><button type="button" class="pin" data-place="'+(deliver?'delivery':'potter')+'">'+icon('map')+'Traçar rota</button></div>'+
    (job?'<p class="pending-job">Preparo em andamento no '+(job.kind==='mill'?'moinho':'forno')+' · '+Math.ceil(job.remaining)+' s de jogo</p>':'');
}
function roadCard(h:Hooks){
  const v=h.expedition?.();
  if(!v)return '';
  const progress=Array.from({length:v.total},(_,i)=>'<i class="'+(i+1<v.leg?'past':i+1===v.leg?'now':'')+'"></i>').join('');
  const name=v.goods==='figos'?'figs':v.goods==='água'?'water':v.goods==='grãos'?'wheat':'bread';
  const extra=!h.visitSaved()?'Progresso disponível só nesta sessão.':h.aboard()?'O jogo guarda a sua posição no último cais.':'O jogo salva a sua posição em terra neste aparelho.';
  return '<section class="road-card" aria-labelledby="road-title">'+
    '<div class="road-title"><div class="road-portrait"><img width="120" height="120" draggable="false" alt="" src="'+import.meta.env.BASE_URL+'inventory/'+name+'.webp"></div><div>'+
    '<div class="road-meta">Volta '+v.cycle+' · Etapa '+v.leg+' de '+v.total+'</div>'+
    '<h3 id="road-title">'+v.title+'</h3><div class="road-dest">'+v.from+icon('next')+v.to+'</div></div>'+
    '<div class="road-fee">'+icon('coin')+'<span>+'+v.reward+' '+(v.reward===1?'moeda':'moedas')+'</span></div></div>'+
    '<div class="road-progress" aria-hidden="true">'+progress+'</div>'+
    '<p class="road-story"><strong>Narrativa do jogo</strong> '+v.story+'</p>'+
    (v.active&&h.aboard()?'<p class="road-order"><strong>Em terra</strong> '+v.detail+'</p>':'')+
    '<div class="road-choices">'+button('travel','compass',v.active?'Ver rota':v.started?'Retomar rota':'Começar rota')+
    (v.active?button('pause-trip','back','Pausar rota'):'')+
    '<small>'+(v.active&&h.visitSaved()&&!h.aboard()?'No mapa, toque em “Seguir” para ir a pé. Mova o personagem para parar.':extra)+'</small></div></section>';
}
function deckGuide(h:Hooks){
  if(!h.aboard?.())return '';
  const pad=activeGamepadFaces(),touch=h.touch&&!pad;
  const key=pad?.b??'Espaço';
  const steer=pad?'Incline o analógico esquerdo para o lado':touch?'Incline o analógico para o lado':'Segure A ou D';
  const tips=[
    ['jump','Pular',(touch?'Toque em Pular':'Aperte '+key)+' sem virar para saltar no lugar.'],
    ['dive','Nadar',steer+'. Quando aparecer “Nadar”, '+(touch?'toque no botão.':'aperte '+key+'.')],
    ['climb','Subir','Aproxime-se da borda do barco ou do cais e '+(touch?'toque em Subir.':'aperte '+key+'.')],
  ];
  return '<section class="deck-guide" aria-labelledby="deck-title"><h3 id="deck-title">No convés</h3>'+
    '<p>Escolha um lado livre. No barco de pesca, recolha a vela e aguarde o fim da manobra.</p><dl>'+
    tips.map(([glyph,label,text])=>'<div><dt>'+icon(glyph)+label+'</dt><dd>'+text+'</dd></div>').join('')+
    '</dl></section>';
}
function guide(h:Hooks){
  const [found,total]=h.discoveries(),deliveries=h.home.trade.delivered;
  const trip=roadCard(h);
  const recovery=h.recover&&h.playing()?
    '<button type="button" data-do="recover" aria-labelledby="recover-title" aria-describedby="recover-info">'+icon('lifebuoy')+
    '<span><strong id="recover-title">Voltar a lugar seguro</strong><small id="recover-info">Você volta ao último ponto em terra firme sem perder o progresso.</small></span>'+icon('next')+'</button>':'';
  return '<section class="mission-summary'+(trip?' with-road':'')+'"><div class="eyeline" id="journal-step"></div><h2 id="journal-title"></h2><p class="guide-copy" id="guide-copy"></p>'+
    '<div class="journey-actions">'+button('map','map','Abrir mapa')+button('bible','book','Bíblia Livre')+button('photo','photo','Modo foto')+'</div></section>'+deckGuide(h)+recovery+trip+
    '<div class="overview"><section>'+icon('compass')+'<div><strong>'+found+' de '+total+'</strong><small>Lugares descobertos</small></div></section>'+
    '<section>'+icon('jar')+'<div><strong>'+deliveries+'</strong><small>'+(deliveries===1?'Jarro entregue':'Jarros entregues')+'</small></div></section>'+
    '<section>'+icon('sun')+'<div><strong>'+PERIOD_LABEL[h.home.period]+'</strong><small>'+(h.regional?'Galileia':'Cafarnaum')+'</small></div></section></div>'+
    '<div class="foot-menu">'+button('community','people','Colabore')+button('credits','helm','Créditos')+button('exit','back','Voltar ao início')+'</div>';
}
function controls(h:Hooks){
  const rows=[
    ['Caminhar','W A S D  /  setas','Analógico à esquerda'],['Correr','Segure Shift','Leve o analógico até a borda'],
    ['Pedir o caminho do poço','Q para escolher, E para confirmar','Troque a ação junto de um morador'],
    ['Acompanhar o guia','Mova-se para assumir o controle','Mova o analógico para assumir'],
    ['Montar jumento na visita','Ao lado dele, Q para escolher e E para subir','Troque a ação até Montar jumento'],
    ['Trotar, frear e recuar','Shift, Espaço e S com a câmera atrás','Borda, Frear e analógico para trás'],
    ['Descer do jumento','E em uma rua livre','Toque em Descer do jumento'],
    ['Fazer carinho','Perto do jumento, escolha com Q e confirme com E','Troque a ação até Fazer carinho'],
    ['Chamar pelo assobio','Depois do carinho, afaste-se de 3 a 15 m e escolha Assobiar','Depois do carinho, afaste-se e escolha Assobiar'],
    ['Pular em terra ou no convés','Espaço','Toque em Pular'],
    ['Saltar pela lateral do barco','A ou D + Espaço','Analógico para o lado + Nadar'],
    ['Subir em mureta de pedra','Pare de frente e aperte Espaço','De frente, toque em Subir'],
    ['Passar por cima correndo','Shift + W e Espaço antes da pedra','Corra de frente e toque em Pular'],
    ['Escada do terraço','E para subir, voltar ou descer','Toque na ação junto à escada'],
    ['Cruzar o vão entre casas','Q até Cruzar o vão, depois E','Trocar ação, depois Cruzar o vão'],
    ['Ganhar impulso na água','Espaço','Toque em Impulso'],
    ['Mergulhar na exploração livre','E em água profunda','Toque em Mergulhar'],
    ['Subir ou descer um pouco','Z sobe e X desce','Segure ↑ ou ↓ e solte para parar'],
    ['Manter a profundidade','C fixa e C volta ao automático','Toque em Fixar ou Auto'],
    ['Examinar a âncora','Q ao ver a pedra, depois E','Trocar ação, depois Examinar âncora'],
    ['Voltar à superfície','E com a ação Voltar à superfície','Toque em Voltar à superfície'],
    ['Nadar de volta pela rota','Q para escolher, E para confirmar','Toque em Voltar ou Parar'],
    ['Subir no cais ou no barco','Espaço junto à borda','Toque em Subir'],
    ['Olhar ao redor','Arraste o mouse','Arraste à direita'],['Interagir','E  /  Enter','Botão de ação'],
    ['Trocar de ação','Q','Trocar ação'],
    ['Pedir passagem na visita','Q até Pedir passagem, depois E','Trocar ação, depois Pedir passagem'],
    ['Pedir o leme na visita','Q perto do pescador, depois E','Trocar ação, depois Pedir o leme'],
    ['Atalhos','R  /  setas e Enter','Toque no círculo dividido'],['Inventário','I','Ícone de bolsa'],['Mapa','M','Ícone de mapa ou radar'],
    ['Ler a passagem','B','Toque no objetivo'],['Modo foto','P','Pausa › Modo foto'],['Pausar e retornar','Esc','Menu e Voltar'],
  ];
  if(h.recover)rows.push(['Voltar a lugar seguro','Esc › Jornada','Menu › Jornada']);
  if(h.regional)rows.push(['Rota de entregas','Esc › Jornada','Menu › Jornada'],['Ir a pé','Mapa › Seguir','Mapa › Seguir'],
    ['Acelerar viagem a pé','T durante o percurso','Toque em 4×'],['Parar percurso','Qualquer tecla de movimento','Mova o analógico'],['Escolher porto','Q perto do barco','Trocar ação perto do barco']);
  if(h.neural)rows.push(['Alternar NR experimental','F8','Ajustes'],['Comparar imagens','F9','Comparar na tela']);
  if(h.fullScreen)rows.push(['Tela cheia','F11','Ajustes']);
  return '<h2 id="journal-title">Como jogar</h2><p>Chegue perto de um morador, animal ou objeto e vire-se para ele. A ação disponível aparece na tela.</p>'+
    '<p>Na exploração livre, pare a um ou dois passos de quem está no seu caminho. Se houver espaço, escolha “Pedir passagem” e aguarde a pessoa sair de lado.</p>'+
    '<p>Em Mapa › Arredores, procure “guia”. Peça a um morador o caminho do poço. Você pode seguir no ritmo dele ou andar sozinho. Ao chegar, tire água e agradeça. Em Ajustes, controle o volume das vozes da rua.</p>'+
    '<p>Entre no lago pela margem ou pule do cais. O nado começa quando a água fica funda. Pare de se mover para boiar.</p>'+
    '<p>Em Mapa › Arredores, marque o Fundo de pedra. Mergulhe com as mãos livres, longe de barcos e em água com mais de 3,1 m. Você começa a subir após 28 segundos ou ao se aproximar do raso.</p>'+
    '<p>Dois fios de anil. Examine a âncora junto ao Fundo de pedra. Procure “Cedro” no mapa para falar com o pescador na popa. Volte à pedra para prender a boia. Mover-se cancela a aproximação.</p>'+
    '<p>Abra Arredores e escolha Terraços. No mapa da região, filtre pela cidade e ative “Com salto” para encontrar casas onde dá para cruzar o vão. A rota leva à base da escada.</p>'+
    '<p>No convés, pule sem virar para saltar no lugar. Para sair pela lateral, vire até aparecer “Nadar”. No barco de pesca, recolha a vela e assuma os remos em águas abertas.</p><div class="key-list">'+
    rows.map(([title,k,m])=>'<div><span>'+title+'</span><b>'+(h.touch?m:k)+'</b></div>').join('')+'</div>'+
    '<p>'+(h.touch?'Para andar e olhar ao redor ao mesmo tempo, use os dois polegares.':'Um clique duplo na cena prende o cursor. Pressione Esc para soltá-lo.')+'</p>'+gamepadHelp(h.regional);
}
function rendererCard(h:Hooks){
  if(!h.desktop)return '';
  if(!h.neural)return '<div class="rtx-panel" data-state="off"><strong>Imagem nativa</strong>'+
    (h.fullScreen?'<div class="rtx-commands">'+button('fullscreen','photo','Tela cheia <kbd>F11</kbd>')+'</div>':'')+'</div>';
  return '<div class="rtx-panel" data-state="pending">'+
    '<label class="line-setting"><span class="rtx-icon"><svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor">'+
    '<path stroke-linejoin="round" d="m12 2 10 5-10 5L2 7l10-5Z M2 12l10 5 10-5 M2 17l10 5 10-5"/></svg></span>'+
    '<span>DLSS 5 Generic · teste local não oficial<small id="rtx-render" role="status"></small></span>'+
    '<input id="rtx-switch" type="checkbox" role="switch" aria-label="Ativar o perfil experimental DLSS 5 Generic"></label>'+
    '<div class="rtx-commands">'+button('compare','switch','Comparar na tela <kbd>F9</kbd>')+
    (h.fullScreen?button('fullscreen','photo','Tela cheia <kbd>F11</kbd>'):'')+'</div>'+
    '<p id="rtx-help"></p></div>';
}
function renderStatus(h:Hooks){
  if(!h.desktop||!h.neural)return;
  const info=h.neural.stats(),ready=info.verified&&info.enabled;
  const panel=$('rtx-switch') as HTMLInputElement;
  panel.disabled=!!info.failed;
  panel.checked=!!info?.enabled;
  const compare=document.querySelector<HTMLButtonElement>('#journal [data-do=compare]')!;
  compare.disabled=!ready||!h.playing();
  compare.innerHTML=icon('switch')+(info?.split?'Sair da comparação':'Comparar na tela')+' <kbd>F9</kbd>';
  const parent=panel.closest<HTMLElement>('.rtx-panel')!;
  parent.dataset.state=ready?'active':panel.disabled?'unavailable':info?.enabled?'pending':'off';
  $('rtx-render').textContent=ready?'Ativo · NR confirmado · '+info.height+'p':
    panel.disabled?'Indisponível · imagem nativa':info?.enabled?h.playing()?'Aguardando o próximo quadro':'Ativar ao entrar no jogo':'Desativado · imagem nativa';
  const where=info?.transport==='shared'?'Memória compartilhada':'Conexão local';
  $('rtx-help').textContent=ready?where+' · '+info!.serviceMs.toLocaleString('pt-BR',{maximumFractionDigits:1})+
    ' ms no último quadro neural. Use F8 para voltar ao nativo.':info.failed?'O módulo local não confirmou a imagem. Reinicie o jogo para tentar novamente.':
    info?.enabled?'A comparação fica disponível após o primeiro quadro confirmado pela RTX.':'Ative e volte ao jogo para processar a imagem na RTX.';
  const city=h.village();
  const level=activityProfile(h.prefs.density,true,h.quality);
  const target=ACTIVITY[level==='auto'?(h.quality==='low'?'light':'high'):level];
  const fmt=(n:number)=>n.toLocaleString('pt-BR');
  const population=city.travellers?fmt(city.total-city.travellers)+' moradores · '+fmt(city.travellers)+' viajantes':
    city.total?fmt(city.total)+' moradores':'';
  $('city-scale').textContent=(population?population+' · ':'')+fmt(city.houses)+' casas';
  $('people-range').textContent='Até '+target.limit+' ativos num raio de '+target.range+' m';
  $('clay-mode').textContent=debrisHz(h.prefs.clayContacts)+' Hz · '+
    (h.prefs.clayContacts?'Colisão entre cacos e com o cenário':'Colisão com o cenário');
}
function simulation(h:Hooks){
  const city=h.village(),p=h.prefs;
  return '<div class="line-setting town-stats">'+icon('people')+
    '<span>'+(h.regional?'População da Galileia':'Vida da cidade')+'<small id="city-scale"></small></span>'+
    '<span>'+city.pieces+' peças · '+city.tables+' mesas</span></div>'+
    select('Circulação de moradores','density',p.density,[['auto','Automática'],
      ...activityKeys.map(k=>[k,ACTIVITY[k].label])],'<span id="people-range"></span>')+
    '<label class="line-setting"><span>Física avançada da cerâmica<small id="clay-mode"></small></span>'+
    '<input data-pref="clayContacts" aria-label="Física avançada da cerâmica" type="checkbox" role="switch" '+(p.clayContacts?'checked':'')+'></label>';
}
function settings(h:Hooks){
  const p=h.prefs,sound=$('soundbtn') as HTMLButtonElement;
  return '<div class="folio-heading"><h2 id="journal-title">Ajustes</h2><span id="render-view"></span></div>'+
    rendererCard(h)+'<div class="settings-group">'+
    select('Qualidade','quality',h.desktop&&p.quality==='auto'?'ultra':p.quality,[...(h.desktop?[]:[['auto','Automática']]),['low','Leve'],['high','Alta'],['ultra','Ultra']],'Sombras, reflexos e detalhe dos personagens')+
    (h.desktop?simulation(h):'')+
    (h.variableResolution?select('Resolução 3D','windowHeight',p.windowHeight,
      WINDOWS_HEIGHT.map(v=>[v,v+'p']),'A largura acompanha a janela, inclusive em ultrawide. A altura de 1080p favorece a fluidez.'):
    select('Resolução','scale',h.desktop?'100':p.scale,[['auto','Automática'],...['75','100','125','150','200'].map(v=>[v,v+'%'])],h.desktop?'Fixa para o módulo local':'Escala da imagem, limitada pelo dispositivo',h.desktop))+
    select('Área de exploração','region',p.region,[['auto','Automática'],['galilee','Galileia'],['town','Cafarnaum']],
      h.regional?'Galileia · seis localidades no mesmo mapa':'Cafarnaum e arredores. A opção Galileia exige mais memória.')+
    select('Pós-processamento','fx',h.desktop?'master':p.fx,[['off','Desativado'],['alto','Alto'],['master','Cinema']],h.desktop?'Cinema com vetores de movimento':'Oclusão e brilho. Cinema inclui filtro temporal.',h.desktop)+
    '<div class="graphics-reload" hidden><span>Reabra o jogo para aplicar as mudanças gráficas.</span>'+button('reload','next','Salvar e reabrir')+'</div>'+
    slider('Sensibilidade da câmera','sensitivity',p.sensitivity,35,200)+slider('Tamanho das legendas','subtitles',p.subtitles,85,150)+
    check(sound.disabled?'Som indisponível':'Som do jogo','sound',sound.ariaPressed==='true',sound.disabled)+
    slider('Vozes na rua · Português do Brasil','voices',p.voices,0,100)+
    check('Câmera acompanha rotas e ações','autoCamera',p.autoCamera)+check('Enquadramentos de conversa','shake',p.shake)+
    check('Interface compacta','compact',p.compact)+check('Exibir quadros por segundo','fps',p.fps)+'</div>'+
    '<div class="foot-menu">'+button('reset','back','Restaurar ajustes')+'<span role="status" id="pref-info"></span></div>';
}

export function setupJournal(h:Hooks){
  const journal=$('journal') as HTMLDialogElement;
  const initial={region:h.prefs.region,quality:h.prefs.quality,fx:h.prefs.fx,windowHeight:h.prefs.windowHeight};
  let page:Section='journey';
  function close(){
    if(!journal.open)return;
    journal.close();h.paused(false);
    if(document.activeElement instanceof HTMLElement)document.activeElement.blur();
  }
  function content(key:Section){
    page=key;journal.dataset.section=key;
    const playing=h.playing();
    const menu=(Object.keys(pages) as Section[]).filter(v=>playing||v==='settings'||v==='controls');
    journal.innerHTML='<div class="journal-top"><div class="logotype">'+icon('helm')+'<span>'+(playing?'Em pausa':h.regional?'Galileia':'Cafarnaum')+'</span></div>'+
      '<nav aria-label="Opções do jogo">'+menu.map(v=>'<button type="button" data-page="'+v+'" aria-pressed="'+(key===v)+'">'+icon(pages[v][0])+pages[v][1]+'</button>').join('')+'</nav>'+
      '<button type="button" data-do="close" class="circle-btn" aria-label="'+(playing?'Voltar ao jogo':'Voltar ao início')+'">'+icon('x')+'</button></div>'+
      '<div tabindex="-1" class="folio">'+(key==='settings'?settings(h):key==='controls'?controls(h):key==='bag'?backpack(h):key==='tasks'?h.tasks.render(icon):guide(h))+'</div>'+
      '<div class="journal-bottom">'+button('close','back',playing?'Voltar ao jogo':'Voltar ao início')+'<span>'+ (h.touch?'Cafarnaum · Galileia':'<kbd>Esc</kbd> Voltar')+'</span></div>';
    if(key==='journey'){
      $('journal-title').textContent=$('objt').textContent||'Cafarnaum';
      $('journal-step').textContent=h.free()?'Exploração livre':$('mk').textContent||'Pescadores de gente';
      const road=h.expedition?.();
      $('guide-copy').textContent=road?.active&&!h.aboard()?road.detail:h.guide();
      if(road)$('journal-step').textContent=road.active?'Rota da Galileia · Etapa '+road.leg+' de '+road.total:'Exploração livre';
    }
    if(key==='settings')report();
  }
  function report(){
    $('render-view').textContent=h.backend+'  ·  '+h.screen();
    renderStatus(h);
    const quality=(v:string)=>h.desktop&&v==='auto'?'ultra':v;
    const expand=(value:string)=>value==='auto'?h.regionalDefault:value==='galilee';
    const pending=expand(h.prefs.region)!==h.regional||quality(h.prefs.quality)!==quality(initial.quality)||(!h.desktop&&h.prefs.fx!==initial.fx)||
      (h.variableResolution&&h.prefs.windowHeight!==initial.windowHeight);
    journal.querySelector<HTMLElement>('.graphics-reload')!.hidden=!pending;
  }
  function open(key:Section){
    if(!h.canOpen()||document.querySelector('dialog[open]'))return;
    if(document.pointerLockElement)document.exitPointerLock();
    h.paused(true);content(key);
    journal.showModal();journal.querySelector<HTMLElement>('.folio')?.focus({preventScroll:true});
  }
  h.neural?.subscribe(()=>{if(journal.open&&page==='settings')renderStatus(h);});
  journal.addEventListener('cancel',e=>{e.preventDefault();close();});
  journal.addEventListener('click',e=>{
    const el=(e.target as Element).closest('button');if(!el)return;
    const {do:action,page:next,place}=el.dataset;
    if(el.dataset.usage){
      const use=el.dataset.usage==='use';
      journal.querySelectorAll<HTMLElement>('[data-usage]').forEach(t=>t.setAttribute('aria-pressed',String(t===el)));
      for(const item of journal.querySelectorAll<HTMLElement>('[data-origin]')){
        item.dataset.place=use?item.dataset.use:item.dataset.origin;
        const sub=item.querySelector<HTMLElement>('small')!;
        sub.textContent=(use?sub.dataset.use:sub.dataset.find)??'';
      }
      return;
    }
    if(next){content(next as Section);journal.querySelector<HTMLElement>('[data-page="'+next+'"]')?.focus();return;}
    if(action==='recover'){
      if(journal.open&&h.playing()&&h.recover){close();h.recover();}
      return;
    }
    if(action==='travel'||action==='pause-trip'){
      if(h.travel(action==='travel'?'start':'pause')){
        close();
        if(action==='travel')h.route('expedition');
      }else close();
      return;
    }
    if(action==='fullscreen'){h.fullScreen?.();return;}
    if(action==='compare'){if(h.neural?.verified){h.neural.compare();close();}return;}
    if(action==='reset'){
      if(h.neural&&!h.neural.stats().enabled)h.neural.toggle();
      Object.assign(h.prefs,defaults);storePreferences(h.prefs);h.apply();
      const sound=$('soundbtn');if(sound.ariaPressed==='false')sound.click();
      content('settings');return;
    }
    close();
    if(place){h.route(place);return;}
    if(action==='photo')h.photo();
    if(action==='bible')$('obj').click();
    if(action==='map')$('mapbtn').click();
    if(action==='credits')$('credbtn').click();
    if(action==='community')document.querySelector<HTMLButtonElement>('#start [data-feedback-open]')?.click();
    if(action==='exit'||action==='reload'){
      h.save();
      if(action==='reload'){
        const u=new URL(location.href);
        if(u.searchParams.get('compat')==='1')u.searchParams.delete('gl');
        for(const key of ['q','fx','compat','region'])u.searchParams.delete(key);
        history.replaceState(null,'',u);
      }
      location.reload();
    }
  });
  journal.addEventListener('input',e=>{
    const target=e.target as HTMLSelectElement|HTMLInputElement;
    const key=target.dataset.pref;
    if(target.id==='rtx-switch'){h.neural?.toggle();renderStatus(h);return;}
    if(key==='sound'){$('soundbtn').click();return;}
    if(!key||!Object.hasOwn(defaults,key))return;
    const v=target instanceof HTMLInputElement?target.type==='checkbox'?target.checked:Number(target.value):target.value;
    if(target.type==='range')target.nextElementSibling!.textContent=v+'%';
    Object.assign(h.prefs,{[key]:v});h.apply();report();
    $('pref-info').textContent=storePreferences(h.prefs)?'Preferências salvas':'Ajustes válidos apenas até fechar esta página.';
  });
  $('pausebtn').onclick=()=>open('journey');
  for(const el of document.querySelectorAll<HTMLButtonElement>('button[data-tool]'))el.onclick=()=>open(el.dataset.tool as Section);
  addEventListener('keydown',e=>{
    if(e.altKey||e.metaKey||e.ctrlKey||e.repeat||e.defaultPrevented||!h.playing())return;
    if(journal.open&&e.code==='KeyI'&&page==='bag'){close();return;}
    if(e.target instanceof Element&&e.target.closest('textarea,select,input,[contenteditable]')||document.querySelector('dialog[open]')||!h.canOpen())return;
    if(e.key==='Escape'){e.preventDefault();open('journey');}
    if(e.code==='KeyI')open('bag');
    if(e.code==='KeyP')h.photo();
  });
  return {open,close};
}
