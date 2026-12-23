// Where things are in the wider Galilee: the projection of the game, heights that are known, water, valleys and settlements.
// The heights are APPROXIMATE spot heights written from general geography, in metres above the sea, not a survey: the elevation
// tiles behind public/world/galilee-r17.bin only cover the square of 30.72 km. See LEIA-ME.md for what replaces them.
export const LAKE = -213, HALF = 30720, SURVEY = 15360;
const LON = 35.575, LAT = 32.881111, R = 6378137, rad = Math.PI / 180, scale = R * Math.cos(LAT * rad);
const merc = lat => Math.log(Math.tan(Math.PI / 4 + lat * rad / 2));
/** Metres east and south of Capernaum, as `Geography` of GTACore. */
export const at = (lat, lon) => ({x: scale * (lon - LON) * rad, z: scale * (merc(LAT) - merc(lat))});

/** Name, latitude, longitude, height above the sea, and how broken the ground is: 0 a plain, 1 as the hills of the survey. */
export const SPOTS = [
  // ---- Lower Galilee, west and south-west of the lake
  ['Khirbet Qana', 32.8215, 35.303, 232, .5], ['Beit Netofa, oeste', 32.812, 35.265, 148, .04], ['Beit Netofa, centro', 32.813, 35.325, 150, .03],
  ['Beit Netofa, leste', 32.816, 35.385, 156, .05], ['Sakhnin', 32.864, 35.297, 235, .35], ['Arraba', 32.852, 35.336, 245, .35],
  ['crista de Yodfat', 32.838, 35.275, 400, .8], ['crista sobre Netofa', 32.836, 35.345, 420, .8], ['monte Netofa', 32.845, 35.375, 526, .9], ['Eilabun', 32.838, 35.4, 215, .5],
  ['Deir Hanna', 32.862, 35.364, 270, .5], ['Hazon', 32.903, 35.395, 480, 1], ['monte Kamon', 32.905, 35.36, 598, 1], ['vale de Beit HaKerem', 32.921, 35.3, 245, .15],
  ['Rama', 32.937, 35.367, 400, .7], ['Majd al-Krum', 32.94, 35.262, 330, .6],
  ['Turan, crista oeste', 32.79, 35.335, 440, .8], ['Turan, cume', 32.791, 35.37, 548, .8], ['Turan, crista leste', 32.795, 35.4, 380, .7], ['Turan, vila', 32.776, 35.374, 235, .3],
  ['vale de Turan, oeste', 32.768, 35.33, 190, .1], ['vale de Turan, leste', 32.77, 35.395, 210, .1], ['Golani', 32.775, 35.408, 220, .2],
  ['Seforis', 32.7535, 35.28, 285, .4], ['Seforis, fontes', 32.737, 35.262, 175, .25], ['Kafr Kanna', 32.747, 35.342, 265, .4], ['Mashhad', 32.738, 35.323, 370, .6],
  ['Reineh', 32.722, 35.312, 330, .6], ['Nazaré', 32.702, 35.2975, 350, .3], ['Nebi Sain', 32.7085, 35.292, 485, .6], ['Har Yona', 32.716, 35.335, 540, .8],
  ['crista leste de Nazaré', 32.7, 35.313, 470, .7], ['monte do Precipício', 32.6835, 35.297, 392, .8], ['Yafia', 32.688, 35.276, 310, .6], ['Migdal HaEmek', 32.677, 35.25, 230, .5],
  ['Ilaniya', 32.755, 35.405, 235, .4], ['Sharona', 32.725, 35.465, 215, .5], ['Yavneel', 32.707, 35.503, 35, .3], ['Alumot', 32.708, 35.548, 30, .5], ['Poriya', 32.733, 35.54, 215, .7],
  ['Kfar Tavor', 32.687, 35.421, 135, .25], ['Kfar Kisch', 32.665, 35.448, 90, .4], ['Tabor, base norte', 32.703, 35.388, 205, .3], ['Tabor, base leste', 32.686, 35.407, 165, .25],
  ['Daberate', 32.6915, 35.3705, 185, .2], ['Tabor, base sul', 32.671, 35.388, 150, .2], ['Ein Dor', 32.655, 35.4, 125, .3],
  // ---- the plain of Jezreel and the hills before the Jordan
  ['Kesulot', 32.665, 35.33, 110, .05], ['Tel Adashim', 32.648, 35.3, 95, .03], ['Jezreel, oeste', 32.655, 35.25, 75, .02], ['Jezreel, sul', 32.608, 35.25, 55, .02], ['Afula', 32.612, 35.29, 62, .02],
  ['Naim', 32.631, 35.349, 225, .2], ['More, cume', 32.6165, 35.36, 515, .7], ['More, leste', 32.61, 35.395, 260, .6], ['More, oeste', 32.612, 35.328, 130, .2],
  ['Tel Yissachar', 32.63, 35.45, 180, .5], ['Ramat Yissachar', 32.62, 35.49, 215, .6], ['Belvoir', 32.6, 35.52, 305, .7], ['Sirin', 32.66, 35.51, 300, .6], ['Menahemia, encosta', 32.668, 35.54, 60, .7],
  // ---- the valley of the Jordan, everywhere above the lake of the game (see `VALLEY`)
  ['Degania', 32.703, 35.575, -204, .02], ['Ashdot Yaakov', 32.665, 35.583, -203, .03], ['Gesher', 32.62, 35.56, -204, .03], ['Shuneh', 32.61, 35.6, -196, .05], ['Zemach', 32.7, 35.6, -200, .02],
  // ---- the heights of Gadara and the south of the Golan
  ['Mevo Hama', 32.738, 35.653, 335, .5], ['Kfar Haruv', 32.76, 35.66, 320, .5], ['Afik', 32.778, 35.702, 335, .3], ['Geshur', 32.81, 35.712, 345, .3], ['Nov', 32.83, 35.783, 430, .2],
  ['Avnei Eitan', 32.82, 35.763, 400, .2], ['Yarmuk, foz', 32.645, 35.575, -205, .05], 
  ['Gadara', 32.656, 35.679, 365, .25], ['Gadara, leste', 32.654, 35.72, 380, .3], ['Malka', 32.672, 35.75, 420, .5], ['Irbid, norte', 32.605, 35.84, 540, .3], ['Kufr Asad', 32.6, 35.71, 340, .5],
  ['encosta de Gadara', 32.652, 35.64, 60, .7], ['encosta sul', 32.612, 35.645, 40, .8], ['Hawran, oeste', 32.76, 35.87, 430, .15], ['Hawran, sul', 32.68, 35.88, 470, .2], ['Tasil', 32.84, 35.89, 520, .1],
  // ---- the Golan
  ['Hispin', 32.85, 35.79, 440, .1], ['Rafid', 32.95, 35.88, 830, .2], ['Peres', 32.962, 35.862, 929, .5], ['Keshet', 32.98, 35.81, 720, .3], ['Shifon', 33.07, 35.772, 970, .6], ['Yosifon', 33.04, 35.8, 900, .5],
  ['Avital', 33.107, 35.79, 1200, .7], ['Bental', 33.127, 35.783, 1165, .7], ['Quneitra', 33.125, 35.825, 945, .1], ['planície de Quneitra', 33.07, 35.85, 960, .15], ['nordeste', 33.14, 35.89, 930, .2],
  ['Golã central', 33.07, 35.7, 540, .35], ['Golã, norte', 33.13, 35.71, 690, .4], ['encosta do Golã', 33.03, 35.66, 240, .7], ['encosta do Golã, norte', 33.12, 35.665, 260, .7],
  // ---- the valley of the Hula and the ridge of Naphtali
  ['Hula, sul', 33.03, 35.605, 74, .04], ['Hula, centro', 33.075, 35.61, 70, .01], ['Hula, norte', 33.125, 35.605, 72, .01], ['Hula, oeste', 33.07, 35.58, 80, .05], ['Hazor', 33.017, 35.568, 215, .3],
  ['Yesha', 33.115, 35.545, 480, .7], ['Ramot Naftali', 33.095, 35.553, 440, .7], ['Quedes', 33.112, 35.528, 450, .4], ['Malquia', 33.098, 35.51, 690, .6], ['Dishon', 33.075, 35.52, 400, .9],
  // ---- Upper Galilee
  ['Alma', 33.053, 35.497, 680, .5], ['Baram', 33.043, 35.435, 740, .5], ['Sasa', 33.028, 35.394, 840, .7], ['Meron, oeste', 32.99, 35.385, 1080, .9], ['Beit Jann', 32.965, 35.38, 920, .9],
  ['Pequiin', 32.975, 35.333, 580, .9], ['Hurfeish', 33.017, 35.345, 640, .8], ['Maalot', 33.017, 35.275, 540, .6], ['Shomera', 33.083, 35.285, 460, .7], ['Rmeish', 33.078, 35.37, 610, .6],
  ['Yaroun', 33.08, 35.42, 760, .6], ['Maroun', 33.105, 35.447, 900, .7], ['Bint Jbeil', 33.12, 35.433, 770, .6], ['Aynata', 33.13, 35.47, 740, .7], ['Ramiyeh', 33.107, 35.3, 560, .7], ['noroeste', 33.14, 35.26, 480, .7], ['Kfar Vradim', 32.99, 35.262, 520, .8],
];

/** Mount Tabor stands alone: a dome on the plain. Its top above the sea, the radius of its foot. */
export const DOMES = [{lat: 32.6865, lon: 35.3905, top: 575, foot: 1750, flat: 260}, {lat: 32.6165, lon: 35.36, top: 515, foot: 1500, flat: 180}];

/** The south of the lake, from the west shore of the survey to the east one. */
export const LAKE_SOUTH = [[-504, 15360], [-560, 15900], [-690, 16500], [-760, 17100], [-740, 17700], [-640, 18300], [-430, 18800], [-120, 19150], [380, 19420], [980, 19560], [1620, 19480], [2230, 19240], [2820, 18860],
  [3380, 18360], [3880, 17800], [4320, 17200], [4680, 16560], [4960, 15920], [5184, 15360]];

/** The Jordan leaves the lake here and winds through its valley, in flood as in Joshua 3:15. The river of the game keeps the level of the lake. */
export const JORDAN = [[-180, 18980], [-330, 19330], [-250, 19720], [160, 19980], [420, 20360], [120, 20760], [-330, 20980], [-420, 21420], [40, 21700], [520, 21960], [430, 22420], [-60, 22640], [-420, 23000], [-180, 23440],
  [330, 23600], [640, 23980], [330, 24400], [-240, 24520], [-660, 24860], [-520, 25320], [-20, 25500], [180, 25900], [-220, 26260], [-760, 26380], [-1080, 26760], [-860, 27200], [-420, 27420], [-460, 27860], [-980, 28020], [-1420, 28300],
  [-1300, 28760], [-880, 28980], [-980, 29420], [-1500, 29560], [-1700, 29960], [-1420, 30340], [-1400, 30720], [-1400, 31400]];
/** The Yarmuk joins it from the east, out of a deep gorge. Points and the height of its bed above the lake of the game. */
export const YARMUK = [[-20, 25500, 0], [620, 25760, 1], [1400, 25900, 3], [2400, 25450, 7], [3600, 24700, 14], [5200, 23700, 26], [6900, 22700, 46], [8500, 22050, 62], [10200, 21500, 80], [12200, 20600, 104], [14400, 19700, 128], [16800, 18900, 158],
  [19600, 18100, 188], [22800, 17300, 222], [26200, 16300, 262], [30720, 15300, 318]];
/** The floor of the valley of the Jordan: its middle line, half its width, and its height above the lake of the game. In the world it
 * falls some 45 m from the lake to the south of this map; here, where one sheet of water is the lake and the river, it stays above it. */
export const VALLEY = [[900, 19300, 2700, 3.2], [900, 21000, 2500, 5], [800, 23000, 2500, 7], [500, 25000, 2700, 8], [0, 27000, 3000, 9], [-700, 29000, 3300, 10], [-1000, 30720, 3500, 11], [-1000, 32000, 3500, 11]];
/** Where the road from Tiberias to Gadara wades through the Jordan, a little below the lake. */
export const FORD = [-70, 19850];

/** The settlements beyond the five of the web version. `at` is the documented place, `square` where the game puts the middle of the town:
 * gentler ground near by. `note` says how sure the place is; LEIA-ME.md has the sources. */
export const TOWNS = [
  {id: 'nazareth', name: 'Nazaré', at: [32.7019, 35.2972], near: [-26000, 20150], homes: 118},
  {id: 'cana', name: 'Caná', at: [32.8215, 35.303], near: [-25250, 6350], homes: 104},
  {id: 'nain', name: 'Naim', at: [32.6312, 35.3486], near: [-21150, 27650], homes: 88},
  {id: 'daberath', name: 'Daberate', at: [32.6915, 35.3705], near: [-19130, 20900], homes: 76},
  {id: 'gadara', name: 'Gadara', at: [32.6556, 35.6789], near: [9720, 25000], homes: 190},
  {id: 'gergesa', name: 'Gergesa', at: [32.8262, 35.6506], near: [7000, 6350], homes: 58},
];
/** Other named places of the map, without houses: seen from afar or passed on the road. */
export const MARKS = [
  {id: 'tabor', name: 'Monte Tabor', at: [32.6865, 35.3905]}, {id: 'sepphoris', name: 'Séforis', at: [32.7535, 35.28]}, {id: 'more', name: 'Colina de Moré', at: [32.6165, 35.36]},
  {id: 'hippos', name: 'Hipos', at: [32.7788, 35.6597]}, {id: 'jezreel', name: 'Vale de Jezreel', at: [32.635, 35.285]}, {id: 'netofa', name: 'Vale de Bete-Netofa', at: [32.814, 35.33]},
  {id: 'jordan', name: 'Rio Jordão', at: [32.665, 35.571]}, {id: 'yarmuk', name: 'Desfiladeiro do Jarmuque', at: [32.695, 35.7]}, {id: 'hazor', name: 'Hazor', at: [33.017, 35.568]}, {id: 'meron', name: 'Monte Meron', at: [32.998, 35.413]},
];
