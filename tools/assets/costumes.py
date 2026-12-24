"""Costume workshop for the six seats.
Blender -b --factory-startup --python tools/assets/costumes.py -- [--preview] [--only=1]
All units in metres. Local +Z up, -Y camera, origin at the table height.
"""
import numpy as np
import bpy, sys, os, math
from pathlib import Path
from math import sin, cos, pi, sqrt, exp, atan2, copysign, floor
from mathutils import Vector
from functools import lru_cache
from bisect import bisect_right
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'client/assets/cast'
QA=ROOT/'qa/costume'
OUT.mkdir(exist_ok=True,parents=True)
QA.mkdir(exist_ok=True,parents=True)
ARGS=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
TAU=2*pi
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
reset()
def srgb(col):
    return tuple(((int(col[k:k+2],16)/255+.055)/1.055)**2.4 for k in [0,2,4])+(1,)
@lru_cache(None)
def mat(c,m=0,r=.62):
    b=bpy.data.materials.new('Salon.'+c+'_'+str(int(m*100))+'_'+str(int(r*100)))
    b.use_nodes=True
    b.diffuse_color=srgb(c)
    b.metallic=m
    b.roughness=r
    root=b.node_tree.nodes['Principled BSDF']
    root.inputs['Base Color'].default_value=srgb(c)
    root.inputs['Roughness'].default_value=r
    root.inputs['Metallic'].default_value=m
    return b
def silk(c): return mat(c,.08,.36)
G=mat('e4af56',.78,.285)
Go=mat('ffda89',.65,.23)
Gd=mat('956230',.60,.32)
PEARL=mat('ffefd9',.14,.21)
IV=mat('efdfbf',.0,.54)
SH=mat('fff4df',0,.5)
E=mat('171521',.08,.42)
D=mat('11131b',0,.65)
W=mat('49261e',.17,.32)
LEATHER=mat('1b363b',0,.39)
PAD=mat('32555a',.05,.40)
class Builder:
    def __init__(self): self.v=[];self.f=[];self.mi=[];self.mats=[]
    def add(self,m,pts,faces):
        off=len(self.v)
        self.v.extend(pts)
        if m not in self.mats:self.mats.append(m)
        mi=self.mats.index(m)
        for face in faces:
            self.f.append(tuple(off+n for n in face));self.mi.append(mi)
    def build(self,label):
        mesh=bpy.data.meshes.new(label)
        mesh.from_pydata(self.v,[],self.f)
        mesh.update()
        for m in self.mats:mesh.materials.append(m)
        mesh.polygons.foreach_set('material_index',self.mi)
        mesh.polygons.foreach_set('use_smooth',[True]*len(self.f))
        obj=bpy.data.objects.new(label,mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj
@lru_cache(None)
def topo(nx,ny,loop,rev):
    ff=[];K=nx if loop else nx+1
    for iy in range(ny):
        k=iy*K
        for ix in range(nx):
            b=k+(ix+1)%K;a=k+ix
            ff.append((a,b,b+K,a+K) if not rev else (a,a+K,b+K,b))
    return ff
def patch(m,fn,nx,ny,loop=False,rev=False):
    pts=[fn(i/nx,j/ny) for j in range(ny+1) for i in range(nx if loop else nx+1)]
    B.add(m,pts,topo(nx,ny,loop,rev))
def mix(a,b,t):return a+(b-a)*t
def interp(rows,q):
    n=len(rows)-1
    if q<=rows[0][0]:return rows[0][1:]
    if q>=rows[-1][0]:return rows[-1][1:]
    i=0
    while rows[i+1][0]<q:i+=1
    a,b=rows[i],rows[i+1]
    t=(q-a[0])/(b[0]-a[0])
    return tuple(mix(x,y,t) for x,y in zip(a[1:],b[1:]))
def curve(controls,s=4):
    ps=list(map(np.asarray,controls))
    out=[]
    for i in range(len(ps)-1):
        a=ps[max(i-1,0)];b=ps[i];c=ps[i+1];d=ps[min(len(ps)-1,i+2)]
        for j in range(s):
            t=j/s
            out.append(b+(c-a)*(.5*t)+(a*2-b*5+c*4-d)*(.5*t*t)+(b*3-c*3+d-a)*(.5*t*t*t))
    return out+ps[-1:]
def tube(m,pts,r=.002,k=6):
    pts=list(map(Vector,pts));count=len(pts)
    dirs=[(pts[min(i+1,count-1)]-pts[max(0,i-1)]).normalized() for i in range(count)]
    x=Vector((1,0,0)) if abs(dirs[0].x)<.84 else Vector((0,1,0))
    vert=[]
    for i,p in enumerate(pts):
        z=dirs[i];y=z.cross(x).normalized();x=y.cross(z)
        R=r(i/(count-1)) if callable(r) else r
        for j in range(k):
            ang=j*TAU/k
            vert.append(p+(x*cos(ang)+y*sin(ang))*R)
    B.add(m,vert,topo(k,count-1,True,False))
def spline(m,p,r=.002,k=6,s=4): tube(m,curve(p,s),r,k)
def oval(m,p,sz,k=12,n=7,ang=0):
    x,y,z=p
    if not hasattr(sz,'__len__'):sz=(sz,)*3
    def fn(u,v):
        f=(v-.5)*(pi-.001)
        a=sz[0]*sin(TAU*u)*cos(f)
        c=sz[2]*sin(f)
        return x+a*cos(ang)-c*sin(ang),y-sz[1]*cos(TAU*u)*cos(f),z+c*cos(ang)+a*sin(ang)
    patch(m,fn,k,n,True)
def band(m,p,rx,rz,r=.002,k=26):
    tube(m,[(p[0]+rx*cos(i*TAU/k),p[1],p[2]+rz*sin(i*TAU/k)) for i in range(k+1)],r,6)
def jewel(p,r,color=PEARL):
    x,y,z=p
    oval(G,(x,y,z),(r,.55*r,r),16,6)
    oval(color,(x,y-.39*r,z),(.69*r,.40*r,.69*r),12,6)
    band(Go,(x,y-.47*r,z),r*.74,r*.74,r*.093,14)
def sp(v,d):return copysign(abs(v)**d,v)
def body_profile(rows,col,k=42,expo=.9,ruffle=0,twist=0,s=3):
    # rows: z, centre x, centre y, halfwidth, depth
    path=curve(rows,s)
    verts=[]
    for h,(z,x,y,rx,ry) in enumerate(path):
        t=h/(len(path)-1)
        for i in range(k):
            p=i*TAU/k
            wave=1+ruffle*sin(t*pi)*(cos(p*7+twist*t)+.32*sin(p*11-2*t))
            verts.append((x+rx*sp(sin(p),expo)*wave,y-ry*sp(cos(p),expo)*wave,z))
    B.add(col,verts,topo(k,len(path)-1,True,False))
def edge(m,fn,th=.002,num=20,k=5):
    tube(m,[fn(t/num) for t in range(num+1)],th,k)
def rail_shape(x):
    return .390+.070*cos(x/.48*pi/2)**2
def sy(x):
    return .22-.075*(x/.47)**2
def armchair():
    def back(u,v):
        x=(2*u-1)*(.462+.012*v)
        z=mix(-.515,rail_shape(x),v)
        # leather quilting on a bow-shaped wooden shell
        a=pi*((x+.058)/.14+z/.151)
        b=pi*((x+.058)/.14-z/.151)
        d=abs(cos(a)*cos(b))
        q=.015*(1-d**.6)+.016*exp(-13*(cos(a)**2+cos(b)**2))
        y=sy(x)+q+.007*sin(v*14+1)**2
        return x,y,z
    patch(LEATHER,back,100,90)
    patch(W,lambda u,v:(back(u,v)[0],sy(back(u,v)[0])+.078,back(u,v)[2]),32,12,False,True)
    for side in [-1,1]:
        def post(t):
            x=side*(.462+.012*t)
            return x,sy(x)+.039,mix(-.515,.39,t)
        edge(W,post,.047,14,14)
        edge(Gd,lambda t:(post(t)[0]+side*.019,post(t)[1]-.041,post(t)[2]),.004,12)
        edge(PAD,lambda t:(post(t)[0]-side*.032,post(t)[1]-.030,post(t)[2]),.014,14,10)
        for i in range(18):
            x,y,z=post(.10+i*.05)
            oval(G,(x,y-.049,z),.0056,8,4)
        x,y,z=post(1)
        oval(W,(x,y,z),(.046,.046,.045),18,8)
        oval(G,(x,y,z+.035),(.026,.026,.021),14,6)
        for a in [-1,1]:
            x=side*.39;y=.025+a*.156
            spline(W,[(x*1.14,y*1.2,-.99),(x,y,-.70),(x,y,-.5)],.027,9)
            oval(Gd,(x*1.14,y*1.2,-.989),(.03,.03,.018),10,4)
    def top(t):
        x=.948*(t-.5)
        return x,sy(x)+.037,rail_shape(x)
    edge(W,top,.045,32,16)
    edge(Gd,lambda t:(top(t)[0],top(t)[1]-.040,top(t)[2]+.018),.004,32)
    edge(PAD,lambda t:(top(t)[0],top(t)[1]-.029,top(t)[2]-.027),.014,32,9)
    for i in range(19):
        x,y,z=top(.05+i*.05)
        oval(G,(x,y-.046,z),.0055,8,4)
    for i in range(-6,8):
        for j in range(-3,6):
            x=(j+(.5 if i%2==0 else 0))*.14-.058;z=i*.0755
            if abs(x)>.424 or z>rail_shape(x)-.052:continue
            oval(PAD,(x,sy(x)+.025,z),(.012,.010,.012),9,4)
    body_profile([(-.56,0,-.038,.37,.16),(-.546,0,-.038,.456,.214),(-.527,0,-.038,.465,.223),(-.502,0,-.038,.45,.226)],W,48,.44,s=2)
    body_profile([(-.503,0,-.038,.43,.202),(-.485,0,-.038,.47,.244),(-.449,0,-.038,.47,.239),(-.411,0,-.038,.42,.194),(-.40,0,-.038,.005,.002)],LEATHER,48,.44,s=2)


class Tailor:
    def __init__(self,i):
        self.i=i
        self.outer=mat(['283447','a42725','632e4d','ecdbc0','512847','183851'][i-1])
        self.satin=silk(['384865','752025','80375f','bb332c','873746','195e6c'][i-1])
        self.accent=silk(['ac2036','391819','902e43','30232c','242636','132138'][i-1])
        self.light=mat(['f1e0bf','edca69','d9bc8f','f9ebd9','e2cab1','acd7d7'][i-1],.15,.37)
        self.factor=[.86,1.02,1.135,.865,.965,1.018][i-1]
        self.chest=[.93,.99,1.12,.94,1,1.02][i-1]
        self.trim=G if i in [2,4] else Gd
        origin=[(-.436,0,.0,.018,.044),(-.410,0,0,.238,.165),(-.336,0,0,.254,.17),(-.21,0,0,.235,.151),(-.1,0,0,.242,.151),(.017,0,-.003,.269,.169),(.126,0,-.008,.292,.185),(.198,0,-.005,.312,.174),(.251,0,0,.317,.159),(.282,0,0,.292,.144),(.305,0,0,.217,.121),(.332,0,-.001,.127,.091),(.346,0,0,.09,.064),(.35,0,0,.021,.022)]
        self.profile=[(z,x,y,rx*self.factor,ry*self.chest) for z,x,y,rx,ry in origin]
        self.rings=sorted(curve(self.profile,5),key=lambda pt:pt[0])
    def front(self,x,z,bias=.0):
        cx,cy,rx,ry=interp(self.rings,z)
        f=min(.999,abs((x-cx)/rx))
        return x,cy-ry*(1-f**(2/.89))**(.89/2)-bias,z
    def panel(self,m,layers,bias=.006,pip=None,sides=(-1,1),bulge=.003):
        # knot rows ordered z ascending: inner, outer, outward offset
        for side in sides:
            for j,(lo,hi) in enumerate(zip(layers,layers[1:])):
                def p(u,v):
                    z,x0,x1,lift=(mix(a,b,v) for a,b in zip(lo,hi))
                    x=mix(x0,x1,u)
                    return self.front(side*x,z,bias+lift+bulge*sin(pi*u))
                N=max(2,round((hi[0]-lo[0])/.008))
                patch(m,p,12,N,False,side<0)
                # A folded satin edge closes the lapel against the chest at grazing angles.
                for u0 in [0.,1.]:
                    def seam(s,v):
                        x,y,z=p(u0,v)
                        h=min(bias+mix(lo[3],hi[3],v)+.001,.012 if self.i==4 else .045)
                        return x+(.0015 if u0==1 else -.0015)*side*sin(pi*s),y+h*s,z
                    patch(m,seam,2,N,False,(side<0)==(u0==0))
                if pip:
                    edge(pip,lambda t:p(1,t),.00185,N,6)
    def chain(self,a,b,sag=.049,bias=.027,col=G):
        x,z=a;dx,dz=b
        def point(t):
            return self.front(mix(x,dx,t),mix(z,dz,t)-4*sag*t*(1-t),bias+.025*sin(t*pi))
        edge(col,point,.0019,28)
        for i in range(22):
            oval(Go,point(i/21),(.0031,.0026,.0026),7,4)
    def neck(self):
        body_profile([(.269,0,0,.081,.077),(.304,0,0,.099,.096),(.382,0,0,.094,.089),(.458,0,0,.118,.106)], D,36,.95)
        col=self.accent if self.i in [2,4,5] else SH
        body_profile([(.26,0,0,.137,.14),(.296,0,0,.133,.129),(.342,0,0,.119,.110),(.357,0,0,.113,.108),(.36,0,0,.092,.092)],col,44,.87)
        for z in [.345,.319] if self.i==2 else [.35]:
            rx=.118 if z>=.345 else .129
            edge(G if self.i in [2,4,6] else self.light,lambda t:(rx*sp(sin(TAU*t),.87),-(rx-.006)*sp(cos(TAU*t),.87),z),.0028,48)
    def arms(self):
        F=self.factor
        for side in [-1,1]:
            k=side
            cx=.288*F
            sf=.90 if self.i in [1,4] else 1.12 if self.i==3 else 1
            r=.099*sf
            h=.31 if self.i!=3 else .302
            c=self.accent if self.i==5 and k==1 else self.outer
            arm=[(-.267,k*(cx+.045),-.047,.025,.022),
                 (-.23,k*(cx+.048),-.062,r*.84,.078),
                 (-.131,k*(cx+.042),-.055,r*.95,.091),
                 (-.081,k*(cx+.046),-.045,r*.94,.091),
                 (-.05,k*(cx+.042),-.041,r,.095),
                 (-.034,k*(cx+.041),-.039,r*.97,.093),
                 (.052,k*(cx+.037),-.028,r*.97,.1),
                 (.148,k*(cx+.034),-.018,r*1.04,.114),
                 (.216,k*(cx+.024),-.008,r*1.06,.117),
                 (.251,k*(cx+.014),-.006,r*.96,.11),
                 (.285,k*(cx-.004),-.002,r*.75,.092),
                 (h,k*(cx-.02),0,r*.36,.054),
                 (h+.004,k*(cx-.026),0,.001,.001)]
            body_profile(arm,c,32,.95,.025,1.55)
            # Sleeve crest lines, under-table elbow bend, black glove
            arm_lut=curve(arm,3)
            def stitch(a,z,bias=.002):
                xo,yo,rx,ry=interp(arm_lut,z)
                wave=1+.024*(cos(a*7*k+1)+.32*sin(a*11*k-1.3))
                return (xo+k*(rx*wave+bias)*sp(sin(a),.95),yo-(ry*wave+bias)*sp(cos(a),.95),z)
            edge(self.outer,lambda t:stitch(pi*.51,-.147+.381*t,.003),.0026,22)
            if self.i in [2,6]:
                for z in [.105,.129,.139]:
                    edge(self.trim,lambda t:stitch(TAU*t,z+.019*sin(TAU*t),.003),.0032,36)
            if self.i in [1,4,5,3]:
                # Embroidered tilted cuff band, gold pearls and floral emblems.
                for z in [.048,.060]:
                    edge(G if self.i!=4 else self.satin,lambda t:stitch(TAU*t,z+.014*sin(TAU*t),.0035),.0023,36)
                if self.i==4:
                    edge(self.satin,lambda t:stitch(.22+.60*t+.12*sin(t*TAU),.072+t*.158),.0025,21)
                    for a,z in [(.51,.117),(.6,.167),(.92,.203),(.3,.188)]:
                        for j in range(5):
                            theta=j*TAU/5
                            edge(self.satin,lambda t:stitch(a+.105*(cos(theta)+cos(theta+TAU*t)),z+.010*(sin(theta)+sin(theta+TAU*t)),.0035),.003,13)
                        oval(G,stitch(a,z,.006),.006,8,4)
                elif self.i in [3,1]:
                    # Circular sleeve emblem with a small lucky star.
                    a=.53
                    z=.153
                    edge(Gd,lambda t:stitch(a+.365*cos(TAU*t),z+.038*sin(TAU*t),.0035),.0026,32)
                    edge(self.satin,lambda t:stitch(a+.414*cos(TAU*t),z+.044*sin(TAU*t),.0035),.0041,32)
                    edge(G,lambda t:stitch(a+.249*cos(TAU*t)**3,z+.031*sin(TAU*t)**3,.004),.0025,28)
                    oval(Go,stitch(a,z,.007),.007,8,5)
                elif self.i==5:
                    for a,z in [(.18,.126),(.63,.175),(.94,.12)]:
                        pts=[stitch(a+j,z+q,.0041) for j,q in [(0,-.047),(.29,0),(0,.047),(-.29,0)]]
                        mid=stitch(a,z,.008)
                        B.add(self.light if z<.160 else self.satin,pts+[mid],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)])
                        tube(G,pts+[pts[0]],.0021)
            spline(c,[(k*(cx+.044),-.058,-.182),(k*cx,-.15,-.176),(k*.184,-.28,-.166)],lambda t:.083-t*.009,24)
            oval(SH,(k*.178,-.286,-.166),(.072,.063,.070),17,8)
            oval(E,(k*.113,-.336,-.166),(.106,.084,.049),16,8)
            for j in range(4):oval(E,(k*(.041+.003*j),-.378+j*.026,-.168),(.059,.020,.019),10,5)
            if self.i in (2,6):
                # Arched epaulettes with scalloped bullion fringe.
                for a,z in enumerate([.283,.309]):
                    ang=-k*.18
                    oval(self.accent if a==0 else self.satin,(k*(cx-.006),0,z),(.138,.116,.025),26,7,ang)
                    edge(Go if a else G,lambda t:(k*(cx-.006)+.138*cos(TAU*t),.116*sin(TAU*t),z-.023*k*cos(TAU*t)),.0035,38)
                for j in range(13):
                    phi=-1.41+j*.230
                    x=k*(cx+.127*cos(phi));y=.118*sin(phi);z=.288-.026*cos(phi)
                    spline(G if j%2 else Go,[(x,y,z),(x+k*.009,y,z-.025),(x+k*.014,y*1.1,z-.052-.008*cos(2*phi))],lambda t:.006-.0018*cos(pi*t),7,3)
                oval(G,(k*(cx-.072),-.013,.348),(.019,.019,.008))
    def stud(self,x,z,sz=.015,c=PEARL,depth=.021):
        jewel(self.front(x,z,depth),sz,c)
    def hem(self):
        # Six separate cutting patterns; sparse seam piping around shoulders and flanks.
        for s in (-1,1):
            line=[self.front(s*x*self.factor,z,.002) for x,z in [(.09,-.382),(.163,-.248),(.196,-.090),(.21,.047),(.233,.153),(.236,.216),(.234,.279)]]
            spline(self.satin,line,.0024)
            seam=self.profile[-7:-1]
            spline(self.satin,[(s*x*self.factor,y,z) for x,y,z in [(.262,.004,.294),(.206,.004,.31),(.135,.007,.334),(.101,.009,.347)]],.003)
            for i in range(3):
                x=s*.093*self.factor
                self.stud(x,-.100-.073*i,.011,self.accent,.012)
    def jacket(self):
        mult=self.factor
        dc=self.i
        # Ivory cotton bib, layered velvet waistcoat and sharply notched satin lapels.
        vest=self.light if dc==3 else self.accent if dc==6 else self.satin
        self.panel(vest,[(-.29,0,.02,0),(-.04,0,.085,0),(.17,0,.174,0),(.275,0,.166,0),(.32,0,.127,0)],.004,bulge=0)
        self.panel(SH,[(-.026,0,.001,0),(.182,0,.114,0),(.296,0,.144,0),(.333,0,.086,0)],.011,IV,bulge=.001)
        for i in range(3):
            self.stud(0,.05+i*.049,.009,self.accent,.017)
        def q(rows):return [(a,b*mult,c*mult,d) for a,b,c,d in rows]
        if dc==3:
            cut=q([(-.12,.001,.015,.0),(.056,.061,.119,.005),(.183,.126,.225,.008),(.236,.135,.238,.006),(.274,.125,.213,.007),(.319,.107,.148,.012)])
        else:
            cut=q([(-.146,.0,.004,.0),(.04,.075,.116,.004),(.18,.123,.214,.007),(.255,.128,.251,.010),(.248+.010,.127,.191,.012),(.267,.126,.181,.013),(.279,.125,.218,.012),(.314,.115,.158,.010),(.33,.103,.127,.011)])
        for s in [-1,1]:
            lapel=self.light if dc==1 else self.accent if dc==5 and s==1 else self.satin
            self.panel(lapel,cut,.014,Go if dc in (3,6) else G,(s,),.008)
            for j,(a,b) in enumerate(zip(cut,cut[1:])):
                edge(self.accent if dc==1 else Gd,lambda t:self.front(s*mix(a[1],b[1],t),mix(a[0],b[0],t),.014+mix(a[3],b[3],t)),.0026,12)
            wing=[(.191,.091,.093,.012),(.262,.031,.133,.014),(.288,.019,.13,.013),(.322,.008,.105,.016),(.346,.016,.071,.017)]
            self.panel(IV if dc==3 else SH,wing,.027,PEARL,(s,),.008)
            if self.i==3:
                for j in range(3):
                    self.stud(s*(.048+.003*j),-.004+j*.040,.010,self.satin,.015)
    def bow(self,fabric,w,depth,z):
        for s in (-1,1):
            def point(u,v):
                a=w*(.12+.86*u)+.008*(2*v-1)**2
                h=(.022+.037*(sin(u*1.85))**1.5)*(v*2-1)
                y=-depth+.027*u-.017*sin(pi*u)-.009*sin(v*TAU*1.5)*sin(pi*u*.87)
                return s*a,y,z+h+.008*u
            patch(fabric,point,16,16,False,s<0)
            oval(fabric,(s*w*.63,-depth+.023,z+.007),(w*.43,.021,.049),20,10,s*.15)
            for j in (0.,1.):
                edge(self.trim,lambda t:point(t,j),.0017,24)
            edge(self.trim,lambda t:point(1,t),.0018,20)
        oval(fabric,(0,-depth-.007,z),(.034,.030,.036),18,10)
    def pin(self,x,z):
        p=self.front(x,z,.039)
        jewel(p,.017,self.accent)
        for j in range(8):
            a=j*TAU/8
            oval(self.light,(x+.021*cos(a),p[1]+.006,z+.021*sin(a)),(.015,.006,.009),12,5,a)
    def cat(self):
        self.jacket()
        for s in (-1,1):
            self.panel(self.accent,[(.065,.047,.05,.0),(.085,.031,.065,.0),(.216,.009,.041,.011),(.269,0,.018,.018)],.024,Gd,(s,))
        self.bow(self.accent,.117,.216,.259)
        p=(0,-.253,.209)
        oval(G,p,(.036,.034,.033),26,16)
        edge(Go,lambda t:(.034*cos(TAU*t),p[1]+.034*sin(TAU*t),p[2]+.003),.004,40)
        for k in [-1,1]:
            oval(E,(k*.012,-.284,.20),(.004,.002,.004))
            spline(E,[(k*.012,-.284,.2),(k*.005,-.283,.194),(0,-.279,.189)],.0019)
        self.pin(.165,.195)
    def pig(self):
        self.jacket()
        self.chain((.037,.08),(.218,.194),.069,.037)
        self.chain((.045,.051),(.218,.194),.078,.043)
        self.stud(.218,.194,.019,self.light,.042)
        self.panel(self.accent,[(.042,0,.002,.012),(.112,0,.051,.016),(.214,0,.027,.016),(.259,0,.037,.02),(.302,0,.043,.024),(.318,0,.031,.019)],.026,G,bulge=.006)
        oval(self.satin,(0,-.232,.232),(.041,.025,.035),20,9)
        jewel((0,-.255,.229),.023,PEARL)
        self.pin(-.178,.188)
    def owl(self):
        self.jacket()
        self.bow(self.accent,.134,.214,.252)
        jewel((0,-.252,.253),.021,mat('21bfb2',.25,.16))
        for i in range(2):
            self.chain((.122,.103),(.279,.212),.055+i*.029,.032)
        for s in [-1,1]:
            for i in range(3):
                x=s*(.024+i*.012)
                edge(self.light,lambda t:self.front(x,.075+i*.02+t*(.14-.02*i),.017),.0015,18)
        for i in range(5):
            a=i*.37-.77
            oval(self.light if i%2 else G,(-.16+.041*sin(a),-.201,.19+.033*cos(a)),(.013,.008,.05),11,5,-a)
        jewel((-.16,-.213,.177),.031,mat('088e9c',.18,.21))


    def monkey(self):
        # Brocade guardsman's coat with key-pattern standing collar and frog fasteners.
        self.panel(self.accent,[(-.336,0,.018,.0),(.132,0,.020,.0),(.235,0,.029,.001),(.278,0,.101,.005),(.294,0,.131,.007),(.343,0,.102,.01)],.012,G)
        for k in (-1,1):
            for offset in (.0,.014):
                spline(G if offset==0 else Gd,[self.front(k*(x+offset),z,.015) for x,z in [(.17,-.27),(.136,-.13),(.148,.03),(.196,.164),(.23,.250),(.227,.280)]],.003)
            for level in range(3):
                a=.025+.078*level
                for j in range(2):
                    def f(t):
                        q=t*TAU
                        return self.front(k*(.068-.058*cos(q)),a+.012*sin(q)+.007*(j*2-1),.031)
                    edge(G,f,.003,22)
                jewel(self.front(k*.128,a,.033),.011,Go)
            for j in range(5):
                x=.149+.014*j;z=.190+j*.013
                edge(Go if j%2==0 else G,lambda t:self.front(k*(x+.015*sin(t*5.3)),z+.017*cos(t*5.3),.02),.0023,15)
        for level in range(3):
            self.stud(0,.025+.078*level,.016,Go,.033)
        jewel((0,-.199,.261),.028,mat('d44421',.1,.21))
        self.chain((-.22,.257),(-.03,.174),.038,.031)
    def fox(self):
        for s in (-1,1):
            q=[(-.073,-.122,-.112,0),(.083,-.066,.018,.006),(.193,.017,.122,.009),(.262,.045,.175,.006),(.312,.068,.14,.011),(.333,.083,.107,.012)]
            bias=.011 if s==-1 else .031
            for c,wid in [(self.accent,1),(self.satin,.86),(IV,.28)]:
                self.panel(c,[(z,x,mix(x,x1,wid),o) for z,x,x1,o in q],bias,G,(s,),.004)
                bias+=.008
            for i in range(2):
                edge(self.satin,lambda t:self.front(s*(.12+.03*i+.06*t),-.09+.19*t,.012),.002,18)
        self.panel(self.accent,[(-.135,0,.192,0),(-.068,0,.196,.001),(.016,0,.202,0)],.009,G)
        for n in range(2):
            edge(G,lambda t:self.front(mix(-.207,.207,t),.005-.014*n,.02),.0023,36)
        self.pin(.128,.212)
        self.pin(.175,.174)
        self.pin(.105,.151)
        for n in range(3):
            spline(G,[(.118+n*.012,-.192,.203),(.123+n*.012,-.215,.158),(.129+n*.012,-.213,.115-n*.015)],.0019)
            oval(Go,(.129+n*.012,-.213,.115-n*.015),(.005,.005,.011))
    def jester(self):
        self.jacket()
        # pleated Venetian ruff with gilt rolled hems
        def ruff(u,t):
            a=TAU*u
            r=.104+.133*t
            f=t**.68
            return r*cos(a),r*sin(a),.351-.031*t+.025*f*sin(a*16)+.005*f*cos(a*3)-.037*t*max(0,-sin(a))**5
        patch(SH,ruff,224,9,True,True)
        edge(G,lambda t:ruff(t,1),.004,225,6)
        edge(self.light,lambda t:ruff(t,.87),.0034,225,5)
        for k in (-1,1):
            for i in range(4):
                x=k*(.118+.028*i);z=.061+.042*i
                px=[self.front(x+j*k,z+q,.04) for j,q in [(0,-.023),(.016,0),(0,.023),(-.016,0)]]
                B.add(G if i%2 else IV,px,[(0,1,2,3) if k>0 else (0,3,2,1)])
                tube(G,px+[px[0]],.0017)
        for j,c in enumerate([mat('b92032',.05,.41),SH,mat('b92032',.05,.41)]):
            a=.206-.082*j
            p=self.front(0,a,.052)
            oval(c,p,.035,19,11)
            for l in range(10):
                phi=l*TAU/10
                oval(c,(.026*cos(phi),p[1]-.011,p[2]+.026*sin(phi)),.011,8,5)
            jewel((0,p[1]-.035,a),.011,Go)
    def sew(self):
        body_profile(self.profile,self.outer,64,.89,s=5)
        self.neck(); self.arms(); self.hem()
        [self.cat,self.monkey,self.pig,self.fox,self.jester,self.owl][self.i-1]()
        for side in (-1,1):
            oval(D,(side*.123,-.145,-.326),(.129,.269,.106),26,14)
            body_profile([(-.973,side*.148,-.328,.069,.073),(-.852,side*.151,-.346,.081,.079),(-.512,side*.144,-.356,.112,.094),(-.419,side*.137,-.343,.109,.11),(-.336,side*.135,-.342,.106,.104),(-.269,side*.132,-.334,.047,.042),(-.263,side*.131,-.33,.003,.009)],D,24,.92,.022,3)
            oval(E,(side*.157,-.398,-.958),(.098,.174,.064),21,10)
def export_cast(i):
    global B
    bpy.ops.object.select_all(action='DESELECT')
    B=Builder();armchair(); chair=B.build('Chair')
    B=Builder();Tailor(i).sew();body=B.build('Suit')
    for ob in [chair,body]:ob.select_set(True)
    bpy.context.view_layer.objects.active=body
    print('COSTUME',i,len(chair.data.polygons),len(body.data.polygons),flush=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/f'body_{i:02d}.glb'),export_format='GLB',use_selection=True,export_yup=True,export_texcoords=False,export_tangents=False,export_cameras=False,export_lights=False)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.data.objects.remove(chair,do_unlink=True);bpy.data.objects.remove(body,do_unlink=True)
def preview():
    global B
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=8
    scene.cycles.max_bounces=2
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1536
    scene.render.resolution_y=1070
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.world=bpy.data.worlds.new('Workshop')
    scene.world.color=(.095,.11,.13)
    for i in range(1,7):
        x=((i-1)%3-1)*1.24
        z=(1-(i-1)//3)*1.31-.069
        pos=Vector((x,0,z-.68))
        for typ in ['body','head']:
            f=OUT/f'{typ}_{i:02d}.glb'
            if not f.exists():continue
            bpy.ops.object.select_all(action='DESELECT')
            before=set(scene.objects)
            bpy.ops.import_scene.gltf(filepath=str(f))
            for ob in set(scene.objects)-before:
                if ob.type=='MESH' and typ=='body':
                    import bmesh
                    bm=bmesh.new();bm.from_mesh(ob.data)
                    bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),plane_co=(0,0,-.065),plane_no=(0,0,1),clear_inner=True)
                    bm.to_mesh(ob.data);bm.free()
                if ob.parent is None:
                    ob.rotation_mode='XYZ'
                    ob.rotation_euler.z=((-1)**i)*.76 if '--angle' in ARGS else 0
                    ob.location+=pos+Vector((0,0,.62 if typ=='head' else 0))
    B=Builder()
    # Neutral mini set for inspection. These pieces are never exported to the game.
    for z in [-.749,.561]:
        patch(LEATHER,lambda u,v:((u-.5)*4,-.28-v*.52,z),1,1,False,True)
        for k in (.42,.70,.73):
            tube(Go,[(-2,-k,z),(2,-k,z)],.0028,8)
        tube(W,[(-2,-.785,z-.019),(2,-.785,z-.019)],.024,14)
        tube(Gd,[(-2,-.807,z-.021),(2,-.807,z-.021)],.004,8)
    patch(mat('142d3c'),lambda u,v:((u-.5)*4.4,.6+.046*cos(TAU*u*35)+.013*sin(u*150),v*3.45-1.42),410,2)
    for x in [-1.86,-.62,.62,1.86]:
        tube(E,[(x,.51,-1.42),(x,.51,2.6)],.034,16)
        for ofs in [-.026,.026]:tube(Gd,[(x+ofs,.487,-1.42),(x+ofs,.487,2.6)],.004,9)
    B.build('Mini salon')
    cam=bpy.data.cameras.new('Lens')
    lens=bpy.data.objects.new('camera',cam)
    scene.collection.objects.link(lens)
    scene.camera=lens
    cam.type='ORTHO';cam.ortho_scale=3.78
    lens.location=(0,-8,1.65)
    lens.rotation_euler=(Vector((0,0,.29))-lens.location).to_track_quat('-Z','Y').to_euler()
    def lamp(p,energy,col,sz):
        l=bpy.data.lights.new('Box','AREA');l.energy=energy;l.color=col;l.shape='DISK';l.size=sz
        ob=bpy.data.objects.new('Box',l);scene.collection.objects.link(ob)
        ob.location=p
        ob.rotation_euler=(Vector((0,0,.35))-ob.location).to_track_quat('-Z','Y').to_euler()
    lamp((-2,-3,3.4),244,(1,.78,.61),3.2)
    lamp((-.1,-2,-.38),54,(1,.86,.71),1.8)
    lamp((-.2,-3,.6),66,(1,.88,.8),2.4)
    lamp((3,-2,2.6),190,(.69,.81,1),2.8)
    lamp((.4,.26,3),165,(1,.66,.33),1.2)
    scene.render.filepath=str(QA/('angle.png' if '--angle' in ARGS else 'front.png'))
    bpy.ops.render.render(write_still=True)
if '--render-only' not in ARGS:
    for i in range(1,7):
        if any(arg.startswith('--only=') and arg!='--only='+str(i) for arg in ARGS):continue
        export_cast(i)
if '--preview' in ARGS:preview()

