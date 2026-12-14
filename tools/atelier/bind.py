"""Anatomical skinning for the finished, clothed residents.
Solves joint weights on welded topology, with separate front/back hem pivots.
Output in metres, local +Z faces the viewer. No executable model is loaded.
"""
import sys,json
import numpy as np
from pathlib import Path
from scipy import sparse
from sculpt import smoothstep as smooth

# Per-reconstruction calibration of the centre line, wrist and hem. Measure
# in the source mesh, before the metric skeleton is applied. Each list of
# clearances is a sample of the space between each arm and the torso.
PROFILES={
    'anciao':dict(height=1.698,male=True,lean=.052,ankle=-.044,gap=.010,centre=.0076,
        arm=[.153,.137,.137,.127,.110,.101,.100,.101,.109],
        shoulder=(.11,.789,.002),elbow=(.144,.63,-.005),
        wrist=(.176,.503,.025),digits=(.179,.444,.043),thumb=(.157,.469,.062),
        ease=.142,hem=.169),
    'hortela':dict(height=1.59,male=False,lean=.066,ankle=-.027,gap=.000,centre=.0073,
        arm=[.147,.134,.124,.113,.097,.087,.081,.082,.096],
        shoulder=(.092,.785,.001),elbow=(.129,.639,.004),
        wrist=(.159,.504,.040),digits=(.169,.450,.057),thumb=(.153,.468,.072),
        ease=.131,hem=.092),
    'viajante':dict(height=1.793,male=True,lean=.034,ankle=-.029,gap=.019,centre=.005,
        arm=[.163,.154,.147,.138,.125,.113,.102,.103,.107],
        shoulder=(.114,.788,.004),elbow=(.163,.640,-.002),
        wrist=(.192,.503,.028),digits=(.194,.445,.034),thumb=(.176,.463,.056),
        ease=.174,hem=.247),
    'escriba':dict(height=1.718,male=True,lean=.056,ankle=-.041,gap=.018,centre=.004,
        arm=[.134,.125,.125,.118,.107,.094,.087,.087,.097],
        shoulder=(.097,.784,.005),elbow=(.137,.645,.004),
        wrist=(.162,.503,.04),digits=(.164,.451,.055),thumb=(.147,.466,.069),
        ease=.118,hem=.225)
}
def bind(root,id):
    d=root/'makers'/id
    seller=id.startswith('feirante')
    potter=id.startswith('oleiro')
    rope=id.startswith('cordoeiro')
    weaver=id.startswith('tecela')
    profile=PROFILES.get(id.split('-')[0])
    male=profile['male'] if profile else potter or rope or id.startswith('pescador')
    height=1.594 if seller else 1.722 if potter else 1.764 if male else 1.647
    if rope:height=1.735
    if weaver:height=1.631
    if profile:height=profile['height']
    body,face=[np.fromfile(d/(name+'.v'),'<f').reshape(-1,6) for name in ['body','head']]
    fb,ff=[np.fromfile(d/(name+'.f'),'<I').reshape(-1,3) for name in ['body','head']]
    f=np.concatenate([fb,ff+len(body)])
    raw=np.concatenate([body,face])[:,:3]
    p,ix=np.unique(raw,axis=0,return_inverse=True)
    p=p.astype(np.float64)
    x,y,z=p.T.copy()
    a=abs(x)
    # Level a slight camera pitch and bring the resting ankle spacing closer
    # to a natural walk. The shoulders keep their original A-pose.
    lean=.054 if seller else .064 if potter else .128 if male else .023
    ankle=-.013 if seller else -.047 if potter else -.077 if male else -.046
    if rope:lean,ankle=.044,-.031
    if weaver:lean,ankle=.042,-.046
    if profile:lean,ankle=profile['lean'],profile['ankle']
    p[:,2]-=(y-.045)*lean+ankle
    p[:,0]-=(profile['gap'] if profile else .036 if seller or weaver else .038 if potter else .026 if rope else .020)*np.clip(x*19,-1,1)*smooth(.54,.24,y)
    # Leave the hair and the jaw unsheared when the thorax straightens.
    centre=.0041 if seller else .0015 if potter else .0058 if male else .0048
    if rope:centre=.0056
    if weaver:centre=-.0020
    if profile:centre=profile['centre']
    p[:,0]-=centre*smooth(.76,.87,y)
    size=len(p)
    joints=[]
    def add(name,parent,pos):
        j=len(joints)
        joints.append(dict(name=name,parent=parent,pivot=list(np.round(np.asarray(pos)*height,7))))
        return j
    hips=add('Hips',-1,(0,.525,0))
    spine=add('Spine',hips,(0,.596,.003))
    spine1=add('Spine1',spine,(0,.695,.002))
    chest=add('Spine2',spine1,(0,.752,.001))
    neck=add('Neck',chest,(0,.82,.006))
    hdz=.016 if male else .018
    head=add('Head',neck,(0,.862,hdz))
    jaw=add('Jaw',head,(0,.901,.024))
    w=np.zeros((size,36))
    def weight(bone,amount): w[:,bone]+=amount
    def split(left,right,amount,t):
        weight(left,amount*(1-t))
        weight(right,amount*t)
    # A sleeve is assigned to its arm only beyond the axilla. The veil hangs
    # behind the shoulders and has its own bend, not either forearm's weights.
    if profile:
        divider=np.interp(y,[.38,.44,.49,.54,.585,.65,.74,.79,.82],profile['arm'])
    elif weaver:
        divider=np.interp(y,[.30,.40,.466,.52,.568,.601,.635,.69,.745,.791,.82],
                             [.194,.17,.161,.152,.135,.117,.103,.090,.088,.091,.099])
    elif rope:
        divider=np.interp(y,[.29,.445,.50,.565,.63,.69,.74,.79,.82],[.16,.151,.139,.124,.113,.101,.092,.095,.107])
    elif potter:
        divider=np.interp(y,[.29,.445,.543,.62,.66,.74,.79,.821,.837],
                          [.17,.162,.151,.132,.114,.103,.094,.094,.105])
    elif male:
        divider=np.interp(y,[.29,.48,.56,.625,.681,.747,.783,.812,.834],
                             [.162,.167,.148,.135,.112,.092,.09,.104,.119])
    else:
        divider=np.interp(y,[.31,.465,.522,.574,.626,.682,.745,.791,.82],
                             [.18,.154,.141,.129,.11,.092,.083,.08,.096])
    band=.003+.028*smooth(.632,.759,y)
    # The scribe's fingertips extend below the usual hand band. Do not
    # assign them to the cloth or thigh during reach and work poses.
    fingertips=smooth(.311,.365,y) if profile else smooth(.35,.405,y)
    arms=smooth(divider-band,divider+band,a)*fingertips*smooth(.848,.803,y)
    if not male:arms*=smooth(-.112,-.046,z)
    leg_mask=smooth(.587,.48,y)*(1-arms)
    upper=1-leg_mask-arms
    neck_mask=smooth(.773,.847,y)
    head_mask=smooth(.818,.871,y)
    if not male:
        hood=smooth(-.026,-.085,z)
        head_mask*=1-.12*hood
    weight(hips,upper*(1-neck_mask)*smooth(.615,.542,y))
    spine_mask=upper*(1-neck_mask)*smooth(.542,.615,y)
    split(spine,spine1,spine_mask*smooth(.795,.674,y),smooth(.601,.70,y))
    weight(chest,spine_mask*smooth(.674,.795,y))
    split(chest,neck,upper*neck_mask*(1-head_mask),smooth(.781,.84,y))
    # A small jaw fall during a greeting, with a soft lip and cheek boundary.
    front=smooth(.03,.065,p[:,2])*smooth(.036,.014,abs(p[:,0]))
    js=smooth(.894 if male else .890,.879 if male else .875,y)*front
    split(head,jaw,upper*neck_mask*head_mask,js)
    def line(u,v):
        delta=np.array(v)-np.array(u)
        return ((p-np.array(u))*delta).sum(axis=1)/np.dot(delta,delta)
    for side,label in [(1,'Left'),(-1,'Right')]:
        # World-space rest pivots in the fitted scan. Flexion planes are X
        # for knees and elbows, Y for neck and forearm twist.
        hip=(side*.052,.517,.002)
        knee=(side*(.052 if male else .050),.281,.008)
        heel=(side*(.059 if male else .052),.046,0.)
        toe=(side*(.068 if male else .060),.018,.064)
        collar=(side*.030,.784,.002)
        shoulder=(side*(.103 if male else .091),.788,.001 if male else .011)
        elbow=(side*(.164 if male else .151),.662 if male else .632,.004 if male else .01)
        wrist=(side*(.203 if potter else .235 if male else .193),.516 if potter else .529 if male else .507,.025 if potter else .043 if male else .023)
        digits=(side*(.219 if potter else .258 if male else .202),.462 if potter else .485 if male else .461,.030 if potter else .056 if male else .035)
        thumb=(side*(.203 if potter else .235 if male else .193),.501 if male else .48,.048 if potter else .075 if male else .046)
        if rope:
            elbow=(side*.149,.648,-.013)
            wrist=(side*.189,.512,.032)
            digits=(side*.199,.458,.038)
            thumb=(side*.176,.470,.054)
        if seller:
            elbow=(side*.151,.640,-.014)
            wrist=(side*.195,.503,.023)
            digits=(side*.211,.442,.031)
            thumb=(side*.18,.468,.050)
        if weaver:
            shoulder=(side*.1,.785,0)
            elbow=(side*.154,.630,-.005)
            wrist=(side*.205,.503,.044)
            digits=(side*.214,.441,.054)
            thumb=(side*.195,.458,.071)
        if profile:
            def pivot(key):
                px,py,pz=profile[key]
                return side*px,py,pz
            shoulder,elbow,wrist,digits,thumb=map(pivot,['shoulder','elbow','wrist','digits','thumb'])
        thigh=add(label+'UpLeg',hips,hip)
        shin=add(label+'Leg',thigh,knee)
        foot=add(label+'Foot',shin,heel)
        toes=add(label+'ToeBase',foot,toe)
        clavicle=add(label+'Shoulder',chest,collar)
        arm=add(label+'Arm',clavicle,shoulder)
        forearm=add(label+'ForeArm',arm,elbow)
        hand=add(label+'Hand',forearm,wrist)
        finger=add(label+'HandIndex1',hand,digits)
        thumb_bone=add(label+'HandThumb1',hand,thumb)
        apron=add(label+'HemFront',thigh,(side*.04,.498,.012))
        hem=add(label+'HemBack',thigh,(side*.04,.498,-.012))
        # Blend the hand into the forearm, fingers into the palm.
        amount=arms*(x*side>0)
        shoulderBlend=smooth(.053,.116,a)*smooth(.838,.788,y)
        amount1=amount*shoulderBlend
        weight(clavicle,amount*(1-shoulderBlend))
        al=line(shoulder,elbow)
        el=line(elbow,wrist)
        to_fore=smooth(.825,1.162,al)
        to_hand=smooth(.815,1.12,el)
        weight(arm,amount1*(1-to_fore))
        weight(forearm,amount1*to_fore*(1-to_hand))
        distal=amount1*to_fore*to_hand
        to_thumb=smooth(.064,.082,p[:,2]) if male else smooth(.044,.053,p[:,2])
        to_thumb*=smooth(wrist[1],digits[1],y)
        weight(thumb_bone,distal*to_thumb)
        split(hand,finger,distal*(1-to_thumb),smooth(digits[1]+.008,digits[1]-.021,y))
        # A long skirt bridges two legs. Its leading and trailing edges swing
        # independently, so the centre of a step never collapses to a point.
        if profile:
            width=.037+.045*smooth(profile['hem']-.032,profile['hem']+.015,y)
            side_mix=smooth(-width,width,x*side)
        elif weaver:
            width=.041+.095*smooth(.039,.071,y)
            side_mix=smooth(-width,width,x*side)
        else:side_mix=smooth(-.042,.042,x*side)
        amt=leg_mask*side_mix
        to_thigh=smooth(.561,.455,y)
        weight(hips,amt*(1-to_thigh))
        lo=amt*to_thigh
        fabric=smooth(.218,.279,y) if potter else smooth(.25,.326,y) if male else smooth(.091,.145,y)
        if profile:
            start=profile['hem']
            edge=np.maximum(abs(x)/.132,abs(p[:,2])/.087)
            fabric=smooth(start-.002,start+.027,y)+smooth(start-.023,start-.009,y)*smooth(.54,.91,edge)
            fabric=np.clip(fabric,0,1)
        elif weaver:
            edge=np.maximum(abs(x)/.132,abs(p[:,2])/.104)
            fabric=smooth(.066,.1,y)+smooth(.042,.054,y)*smooth(.52,.89,edge)
            fabric=np.clip(fabric,0,1)
        elif not male:
            fabric=np.maximum(fabric,smooth(.099,.117,abs(x))*smooth(.075,.112,y))
        fabric*=smooth(.492,.355,y)
        split(hem,apron,lo*fabric,smooth(-.075,.075,p[:,2]))
        limb=lo*(1-fabric)
        shin_amount=smooth(.314,.247,y)
        foot_amount=smooth(.078,.029,y)
        weight(thigh,limb*(1-shin_amount))
        weight(shin,limb*shin_amount*(1-foot_amount))
        split(foot,toes,limb*shin_amount*foot_amount,smooth(.048,.088,p[:,2]))
    # Diffusion on the welded vertex graph keeps weights continuous through
    # atlas seams and the replacement face. Retain four influences per vertex.
    edges=ix[f][:,[0,1,1,2,2,0]].reshape(-1,2)
    mat=sparse.csr_matrix((np.ones(len(edges)),edges.T),shape=(size,size))
    mat+=mat.T
    m=sparse.diags(1/np.maximum(np.asarray(mat.sum(axis=1)).ravel(),1))@mat
    w=w[:,:len(joints)]
    for i in range(8):w+=.48*(m@w-w)
    ids=np.argsort(-w,axis=1)[:,:4]
    weights=np.take_along_axis(w,ids,axis=1)
    weights/=np.maximum(1e-12,weights.sum(axis=1))[:,None]
    assert abs(weights.sum(axis=1)-1).max()<1e-5
    for name,selection in [('body',ix[:len(body)]),('head',ix[len(body):])]:
        np.column_stack([p[selection]*height,ids[selection],weights[selection]]).astype('<f4').tofile(d/(name+'.rig'))
    rig=dict(height=height,joints=joints,male=male,lean=lean)
    if profile:rig['armEase']=profile['ease']
    (d/'rig.json').write_text(json.dumps(rig))
    print(id,len(joints),'joints',len(raw),'weighted vertices')
if __name__=='__main__':
    for who in sys.argv[2:]:bind(Path(sys.argv[1]),who)
