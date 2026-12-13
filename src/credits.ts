// Credits shown in the game (start card link, HUD button, end card). The BLIVRE notice is the authors' text, to be
// copied exactly (biblia-conectada/ATTRIBUTION.md); test/data.test.ts checks it is here unchanged.
import { BUILD_SHORT } from "./build-info.ts";
import {GROUND_MATERIAL_CREDITS_R13} from './ground-materials.ts';
import {FACADE_MATERIAL_CREDIT,HOUSE_CREDITS} from './facade-materials.ts';

export const BLIVRE_NOTICE =
  "Todas as Escrituras em português citadas são da Bíblia Livre (BLIVRE), Copyright © Diego Santos, Mario Sérgio, e Marco Teles, http://sites.google.com/site/biblialivre/ - fevereiro de 2018. Licença Creative Commons Atribuição 4.0 Brasil (http://creativecommons.org/licenses/by/4.0/br/). Reprodução permitida desde que devidamente mencionados fonte e autores.";

// short lines for the end card, as in the reels' end card
export const SHORT = [
  "Texto: Bíblia Livre (CC BY 4.0 BR) · Geocodificação: OpenBible.info (CC BY 4.0)",
  "Relevo: SRTM/GMTED2010 (USGS), ETOPO1 (NOAA), Mapzen · Malhas: Alex / Tripo",
];

export const SECTIONS: { h: string; p: string[]; quote?: string }[] = [
  { h: "Texto bíblico", quote: BLIVRE_NOTICE, p: [
    "As legendas identificadas como Bíblia Livre são trechos literais dos versículos citados. Os colchetes da BLIVRE (palavras acrescentadas pelos tradutores) não aparecem nas falas usadas aqui.",
    "Na Bíblia do jogo, a ordem das passagens é o roteiro editorial de leitura do Bíblia Conectada: uma ordem ampla, não uma cronologia histórica harmonizada. Os versículos dos outros momentos dessa leitura aparecem como estão na BLIVRE, sem alteração.",
  ] },
  { h: "Narrativa do jogo", p: [
    "Os textos com a etiqueta Narrativa do jogo são autorais, inspirados em Marcos 1:16–20. Contextualizam a jornada e não são citações bíblicas nem transcrições históricas. Orientação identifica ajuda de controles e navegação.",
  ] },
  { h: "Lugares", p: ["Geocodificação: OpenBible.info Bible Geocoding Data, CC BY 4.0. O nome em português de cada lugar é o que a BLIVRE escreve."] },
  { h: "Relevo", p: [
    "AWS Terrain Tiles (Mapzen): SRTM e GMTED2010 (USGS), ETOPO1 (NOAA). O chão e o horizonte vêm desses dados; o fundo do lago é nosso (os dados só têm a superfície da água).",
  ] },
  { h: "Modelos 3D", p: [
    "Herói, barco, pedras, muro e redes usam malhas geradas por Alex no Tripo Pro. O jogo constrói as casas a partir de plantas modulares e gera a vegetação a partir de galhos, cascas e folhas.",
    "Os moradores da rua usam personagens adultos com esqueleto, criados para o jogo a partir de estudos de figura e rosto gerados com IA. A base de menor detalhe usa materiais e formas do MakeHuman e linho de colormass e Rico Cilliers, via Poly Haven, sob CC0.",
    "Simão usa um modelo do acervo do projeto. A edição instalada pode carregar também os modelos de André, Tiago e João. Os gestos aproveitam a articulação dos personagens. A aparência e os movimentos são interpretações artísticas.",
    "Os modelos e mapas de textura têm condições de uso separadas da licença MIT do código.",
  ] },
  { h: "Cenário e materiais", p: [
    'Casas de basalto, pátios e vielas: referências arqueológicas apresentadas pelo <a href="https://cmc-terrasanta.com/en/media/news/13281/capernaum,-peter%27s-hometown" target="_blank" rel="noopener noreferrer">Studium Biblicum Franciscanum / Christian Media Center</a>. Pesca e redes: Marcos 1:16–20, na BLIVRE.',
    'Texturas de chão: Rocky Gravel, Dimitrios Savva e Dario Barresi / <a href="https://polyhaven.com/a/rocky_gravel" target="_blank" rel="noopener noreferrer">Poly Haven</a>, CC0. Material fotográfico usado como referência de superfície, não escaneamento de Cafarnaum.',
    ...GROUND_MATERIAL_CREDITS_R13.map(source=>`Superfície ${source.name}: ${source.author} / <a href="${source.url}" target="_blank" rel="noopener noreferrer">Poly Haven</a>, CC0. Referência contemporânea de material para a recriação artística.`),
    `Madeira ${FACADE_MATERIAL_CREDIT.name}: ${FACADE_MATERIAL_CREDIT.author} / <a href="${FACADE_MATERIAL_CREDIT.url}" target="_blank" rel="noopener noreferrer">Poly Haven</a>, CC0.`,
    ...HOUSE_CREDITS.map(s=>`Material ${s.name} de ${s.author} / <a href="${s.url}" target="_blank" rel="noopener noreferrer">Poly Haven</a>, CC0.`),
    'Céu: Kloofendal 48d Partly Cloudy (Pure Sky), Greg Zaal e Jarod Guest / <a href="https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky" target="_blank" rel="noopener noreferrer">Poly Haven</a>, CC0. Referência fotográfica contemporânea para o ambiente artístico.',
  ] },
  { h: "Árvores, céu e som ambiente", p: [
    "As cascas vêm de Bark Willow 02, de Charlotte Baglioni, e Palm Tree Bark, de Dimitrios Savva e Rico Cilliers. O entardecer usa Evening Road 01, de Jarod Guest e Sergej Majboroda. A noite usa Qwantani Moonrise, de Greg Zaal e Jarod Guest. Poly Haven, CC0.",
    "Passos, objetos e água usam trechos de PotatokingXII, Nox_Sound, HenKonen, Fantozzi, Kenney Vleugels e laughatlantic, sob CC0. As gravações e os panoramas são referências modernas.",
  ] },
  { h: "Código e fontes tipográficas", p: [
    "three.js (MIT). Inter, de The Inter Project Authors, Marcellus, de Brian J. Bonislawsky, Space Grotesk e Space Mono (SIL Open Font License 1.1).",
    `Versão do jogo: commit ${BUILD_SHORT}.`,
  ] },
  { h: "Visitas", p: [
    "O endereço publicado do jogo conta visitas com o Web Analytics da Vercel. O jogo envia o endereço da página sem os parâmetros e, quando existe, o site que trouxe a visita; a Vercel deriva do pedido o país, o tipo de aparelho, o sistema e o navegador. O script de contagem não grava cookies.",
    "Progresso, apelido e código de recuperação não fazem parte dessa contagem.",
  ] },
  { h: "Arte da abertura", p: [
    "Conceito artístico criado com IA para Alex. Indica a direção visual do projeto; não é uma captura do jogo nem uma demonstração de DLSS. A arte tem condições separadas do código MIT.",
  ] },
  { h: "O que é recriação", p: [
    "Este jogo é uma recriação, não uma reconstituição histórica.",
    "O traçado dos pátios, casas e caminhos é uma composição do jogo sobre o relevo medido em época moderna. Não representa uma planta comprovada do século I nem altera o nível do lago para aproximar a vila da água.",
    "A quantidade de moradores e animais, as rotinas, os ofícios, as casas, as bancas e as instalações do porto são escolhas de cenário e jogabilidade. A população simulada não corresponde a um censo antigo.",
    "Onde ficam Simão e André na praia, a distância de \"um pouco mais adiante\" (Marcos 1:19) e quantos empregados estão no barco (Marcos 1:20 não diz) são escolhas do jogo.",
  ] },
];
