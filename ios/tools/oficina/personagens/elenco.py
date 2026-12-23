"""Who is made, from which private files, and where things are on each body (metres, x to the left of the figure, y up, the front as in the file)."""
import os
import numpy as np
from malha import step
from dataclasses import dataclass, field

HERE = os.path.dirname(os.path.abspath(__file__)); IOS = os.path.normpath(os.path.join(HERE, '..', '..', '..')); PRIVATE = os.path.join(IOS, 'PrivateAssets')
SOURCES = os.environ.get('GTA_SOURCES', 'D:/BentoLabs/01-Projetos/grand-testament-adventure/assets-src/tripo-r1/source')


@dataclass
class Person:
    game: str; source: str; scale: float
    neck: float                     # height where the head begins
    eyes: tuple                     # middle between the eyes
    front: int = 1                  # 1 when he looks towards +z in the file
    wrist: float = .7               # distance of the wrist from the middle, as the file stands
    triangles: int = 30000
    share: tuple = (.2, .26, .11, .07)   # of the triangles: face, hair, hands, feet
    pieces: int = 70                # of the picture
    walk: str = 'walk'              # its name in the file
    idle: str = ''                  # the same for his rest, when the file has one
    command: bool = False           # upright like Him: only the hero
    belt: float = 1.07              # where the skirt begins, and where it ends
    hem: float = .155
    mantle_end: tuple = ()          # three places down the free end of the mantle
    mantle_free: object = None      # how free each place of the mantle is
    hair: dict = field(default_factory=dict)   # where locks hang from
    # The face as its own picture shows it: middle line, eyes (distance from the middle, height, half width, half height), brows, nostrils (height), mouth (height, half width), chin.
    traits: dict = field(default_factory=dict)
    # Places (x, y, 'f' front or 'c' back) where the colour of a material can be taken, and where that material can be at all.
    seeds: dict = field(default_factory=dict); where: dict = field(default_factory=dict)
    fingers: bool = False           # the file ends at the wrists: finger joints are added
    skin: tuple = (1, 1, 1)         # gain of the skin: one picture came out orange
    cloth: tuple = (1, 1, 1)        # gain of the tunic: one came out nearly black


def _p(name): return os.path.join(PRIVATE, name + '.glb')
def _s(name): return os.path.join(SOURCES, name + '.glb')


def fisher(name, scale, neck, depth, belt, hem, traits, rope, tunic, leather, hair, walk='walk', idle='idle', **more):
    """The four fishermen: they look back in their files, stand with their arms out, and wear a short tunic with a rope and sandals."""
    dark = -traits['middle']; skin = [(dark, traits['brow'] + .025, 'f'), (.5, 1.31, 'f'), (-.5, 1.31, 'f'), (.11, hem - .12, 'f'), (-.11, hem - .12, 'f'), (.12, hem - .15, 'c'), (-.12, hem - .15, 'c')]
    return Person(_p(name + '-fina'), _s(f'pescador-{name}-r1-source'), scale, neck, (traits['middle'], traits['eye'][1], depth), front=-1, wrist=.62, triangles=29000, walk=walk, idle=idle, belt=belt, hem=hem, traits=traits,
        hair={} if hair else dict(back=(0, neck + .13, .055), L=(-.09, neck + .13, 0), R=(.09, neck + .13, 0)), share=(.2, .22, .13, .09),
        seeds=dict(skin=skin, hair=[(0, neck + .20, 'c'), (.05, neck + .14, 'c'), (-.05, neck + .14, 'c'), (0, traits['brow'] + .10, 'f')], tunic=tunic, rope=rope, leather=leather),
        where=dict(hair=lambda x, y, z: y > neck - .02, leather=lambda x, y, z: y < .14, rope=lambda x, y, z: (y > min(belt - .37, hem + .06)) & (y < belt + .06) & (abs(x) < .25), tunic=lambda x, y, z: (y > hem - .04) & (y < neck + .06) & (abs(x) < .43) & ~((y > traits['chin'] - .05) & (-z > depth - .075) & (abs(x) < .09)), mantle=lambda x, y, z: y > 9,   # a chin is never woven, whatever the colour of the beard
                   skin=lambda x, y, z: (y > neck - .17) & (abs(x) < .12) | (y < hem + .04) | (abs(x) > .26)), **more)


CAST = dict(
    heroi=Person(_p('heroi'), _s('heroi-r1-walk-rigged-inplace'), 1.7956187704602484, 1.47, (.012, 1.625, .10), wrist=.41, triangles=44000, command=True, belt=1.07, hem=.155,
        mantle_end=((.205, .92, .03), (.225, .76, .035), (.240, .61, .035)), mantle_free=lambda x, y, z: step(x, .12, .19) * step(-y, -.92, -.76), hair=dict(back=(0, 1.60, -.055), L=(.088, 1.60, .0), R=(-.088, 1.60, .0)),
        traits=dict(middle=.0009, eye=(.0325, 1.6362, .0124, .0040), brow=1.6508, nostril=1.5955, wing=.0150, mouth=(1.5709, .0245), chin=1.5230, iris=(.085, .042, .020)),
        seeds=dict(skin=[(.04, 1.575, 'f'), (-.42, .98, 'f'), (-.03, 1.56, 'f'), (.42, .98, 'f'), (-.165, .165, 'f'), (.165, .165, 'f'), (-.16, .16, 'c')], hair=[(0, 1.70, 'c'), (.05, 1.6, 'c'), (-.05, 1.6, 'c'), (.1, 1.6, 'f')], tunic=[(-.12, 1.3, 'f'), (-.1, .6, 'f'), (-.15, 1.3, 'c'), (-.15, .5, 'c'), (.1, .4, 'f'), (-.3, 1.15, 'f')],
                   mantle=[(.12, 1.25, 'f'), (.1, 1.1, 'c'), (.1, .75, 'c'), (.2, .7, 'f')], rope=[(-.03, .93, 'f'), (-.015, .86, 'f'), (-.1, 1.1, 'f')], leather=[(-.18, .009, 'f'), (.17, .009, 'f'), (-.187, .108, 'f'), (.187, .108, 'f'), (-.17, .02, 'c')]),
        where=dict(hair=lambda x, y, z: y > 1.42, leather=lambda x, y, z: y < .14, rope=lambda x, y, z: (y > .66) & (y < 1.13) & (abs(x) < .22), tunic=lambda x, y, z: (y > .13) & (y < 1.52), mantle=lambda x, y, z: (y > .35) & (y < 1.53), skin=lambda x, y, z: (y > 1.42) | ((y < .22) & (np.hypot(abs(x) - .160, z + .035) < .062)) | (y < .12) | (abs(x) > .25))),
    andre=fisher('andre', 1.796234, 1.452, .0912, 1.015, .5875, dict(middle=.0004, eye=(.0345, 1.6246, .0122, .0043), brow=1.6360, nostril=1.5790, wing=.0175, mouth=(1.5534, .0235), chin=1.5050, iris=(.045, .022, .011)),
        rope=[(0, 1.005, 'f'), (.10, .82, 'f'), (.0, 1.03, 'c'), (-.08, 1.0, 'f')], tunic=[(.1, 1.3, 'f'), (-.1, 1.2, 'f'), (-.1, .7, 'f'), (.02, .85, 'f'), (0, 1.3, 'c'), (.08, .8, 'c'), (.3, 1.3, 'f'), (-.3, 1.3, 'f')], leather=[(.19, .012, 'f'), (-.19, .012, 'f'), (.19, .066, 'f'), (-.19, .066, 'f'), (.17, .02, 'c')], hair=0),
    joao=fisher('joao', 1.736217, 1.413, .0745, 1.0, .557, dict(middle=-.0010, eye=(.0301, 1.5793, .0118, .0048), brow=1.5919, nostril=1.5373, wing=.0170, mouth=(1.5125, .0215), chin=1.4660, iris=(.055, .040, .028)),
        rope=[(0, .985, 'f'), (-.094, .8, 'f'), (.0, 1.02, 'c'), (.08, .995, 'f')], tunic=[(.1, 1.3, 'f'), (-.1, 1.2, 'f'), (.1, .7, 'f'), (.0, .85, 'f'), (0, 1.3, 'c'), (.08, .8, 'c'), (.3, 1.33, 'f'), (-.3, 1.33, 'f')], leather=[(.22, .03, 'f'), (-.22, .03, 'f'), (.22, .066, 'f'), (-.22, .066, 'f'), (.2, .02, 'c')], hair=1),
    tiago=fisher('tiago', 1.842019, 1.498, .0894, 1.03, .640, dict(middle=.0088, eye=(.0352, 1.6773, .0132, .0042), brow=1.6899, nostril=1.6334, wing=.0172, mouth=(1.5995, .0260), chin=1.5520, iris=(.070, .036, .018)),
        rope=[(0, 1.02, 'f'), (-.097, .85, 'f'), (.0, 1.055, 'c'), (.08, 1.025, 'f')], tunic=[(.1, 1.35, 'f'), (-.1, 1.25, 'f'), (.1, .75, 'f'), (.0, .9, 'f'), (0, 1.3, 'c'), (.08, .8, 'c'), (.3, 1.36, 'f'), (-.3, 1.36, 'f')], leather=[(.21, .03, 'f'), (-.21, .03, 'f'), (.21, .066, 'f'), (-.21, .066, 'f'), (.2, .02, 'c')], hair=1),
    simao=fisher('simao', 1.0, 1.437, .0957, 1.0, .510, dict(middle=.0061, eye=(.0350, 1.6152, .0122, .0045), brow=1.6260, nostril=1.5677, wing=.0185, mouth=(1.5376, .0270), chin=1.4900, iris=(.060, .030, .014)),
        rope=[(0, .985, 'f'), (-.125, .8, 'f'), (.0, 1.015, 'c'), (.08, .99, 'f')], tunic=[(.1, 1.3, 'f'), (-.1, 1.2, 'f'), (.1, .7, 'f'), (.0, .85, 'f'), (0, 1.3, 'c'), (.08, .8, 'c'), (.3, 1.36, 'f'), (-.3, 1.36, 'f')], leather=[(.21, .012, 'f'), (-.21, .012, 'f'), (.21, .066, 'f'), (-.21, .066, 'f'), (.2, .02, 'c')], hair=1, walk='simao-walk-r11', idle='simao-idle-r11', fingers=True, skin=(.84, .97, 1.26), cloth=(1.6, 1.55, 1.5)),
)
