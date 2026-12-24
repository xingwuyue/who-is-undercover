"""Original stage masks. Regenerate via Blender -b --factory-startup -P tools/assets/masks.py -- [1 .. 6] [preview].
All dimensions in mm. The viewer looks toward +Y (the artisan's depth coordinate here points out of the face).
"""
import bpy, sys
from pathlib import Path
from math import sin,cos,pi,tau,sqrt,exp,atan2
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'client/assets/cast'
QA=ROOT/'qa/masks'
OUT.mkdir(parents=True, exist_ok=True)
QA.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene
def col(hex):
    return tuple(((int(hex[i:i+2],16)/255+.055)/1.055)**2.4 for i in (0,2,4))
def enamel(name,hex,r=.30,m=.08,em=0):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    b=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    rgba=col(hex)+(1,)
    b.inputs["Base Color"].default_value=rgba
    b.inputs["Metallic"].default_value=m
    b.inputs["Roughness"].default_value=r
    if em:
        b.inputs['Emission Color'].default_value=rgba
        b.inputs['Emission Strength'].default_value=em
    mat.diffuse_color=rgba
    mat.use_backface_culling=True
    return mat
G=enamel('Ormolu','EAB258',.265,.67)
L=enamel('Gilt edges','FFE2A1',.235,.62)
D=enamel('Antique bronze','925424',.325,.62)
K=enamel('Silk coif','1F1525',.65,0)
B=enamel('Black lacquer','190E1C',.29,.10)
OB=enamel('Obsidian','0D0712',.13,.07)
W=enamel('Ivory','FFF1D8',.27,.02)
P=enamel('Petal','F97C76',.32,.04)
R=enamel('Vermilion','DF2A20',.26,.20)
V=enamel('Oxblood','730E25',.3,.24)
M=enamel('Malachite','009B83',.21,.28)
H=enamel('Catchlight','FFF9DA',.14,.1,.70)
A=enamel('Amber','EF8123',.18,.32)
N=enamel('Indigo','152C50',.31,.25)
T=enamel('Peacock','006478',.25,.32)
O=enamel('Chestnut','6B2D16',.35,.14)
SW=enamel('Milk','FFFADD',.27)
S=enamel('Rose enamel','F3A38E',.36,.04)
SP=enamel('Terracotta','B44549',.25,.16)
SG=enamel('Shell','FFD4B7',.34,.03)
XX=enamel('Royal velvet','5C2351',.46,.15)
SIDES=(-1,1)
def start(i):
    global verts,faces,ids,mats,ix
    ix=i;verts=[];faces=[];ids=[];mats=[]
def mesh(nodes,polys,mat,flip=False):
    base=len(verts)
    if mat not in mats:mats.append(mat)
    mid=mats.index(mat)
    verts.extend([(x*.001,-d*.001,z*.001) for x,d,z in nodes])
    for p in polys:
        faces.append(tuple(base+v for v in (reversed(p) if flip else p)))
        ids.append(mid)
def finish():
    name='Masque_%02d'%ix
    data=bpy.data.meshes.new(name)
    data.from_pydata(verts,[],faces)
    for m in mats:data.materials.append(m)
    data.polygons.foreach_set('material_index',ids)
    data.polygons.foreach_set('use_smooth',[True]*len(faces))
    data.update()
    obj=bpy.data.objects.new(name,data)
    scene.collection.objects.link(obj)
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True);bpy.context.view_layer.objects.active=obj
    if "noexport" not in sys.argv: bpy.ops.export_scene.gltf(filepath=str(OUT/('head_%02d.glb'%ix)),use_selection=True,export_format='GLB',export_yup=True,export_animations=False,export_texcoords=False,export_extras=False)
    print('BUILT',ix,len(verts),sum(len(p)-2 for p in faces),'triangles', flush=True)
    return obj

def connect(n,rows,close=True):
    return [(k*n+i,k*n+(i+1)%n,(k+1)*n+(i+1)%n,(k+1)*n+i) for k in range(rows-1) for i in range(n if close else n-1)]

def ball(c,r,mat,n=24,tilt=0):
    x,d,z=c
    if type(r) in (int,float):r=(r,r,r)
    rx,rd,rz=r;rows=n//2+1
    pts=[]
    for j in range(rows):
        phi=(j/(rows-1)-.5)*(pi-.0001)
        for i in range(n):
            a=tau*i/n
            u=rx*cos(phi)*sin(a);v=rz*sin(phi)
            pts.append((x+u*cos(tilt)-v*sin(tilt),d+rd*cos(phi)*cos(a),z+v*cos(tilt)+u*sin(tilt)))
    mesh(pts,connect(n,rows),mat)

def smooth(points,sub=5,loop=False):
    if sub==1:return list(points)+([points[0]] if loop else [])
    out=[]
    n=len(points)
    for i in range(n if loop else n-1):
        p=[points[(i+j)%n if loop else min(n-1,max(0,i+j))] for j in (-1,0,1,2)]
        for k in range(sub):
            t=k/sub
            out.append(tuple(.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t*t*t) for a,b,c,d in zip(*p)))
    return out+[points[0] if loop else points[-1]]
def tube(pts,r,mat,n=7,sub=1,loop=False):
    ps=smooth(pts,sub,loop)
    centers=[Vector(p[:3]) for p in ps]
    nodes=[];e1=None
    for i,p in enumerate(centers):
        a=centers[i-1 if i else -2 if loop else 0]
        b=centers[i+1 if i+1<len(ps) else 1 if loop else i]
        tangent=(b-a).normalized()
        if e1 is None:
            e1=Vector((0,1,0)) if abs(tangent.y)<.9 else Vector((0,0,1))
        e1=(e1-tangent*e1.dot(tangent)).normalized()
        e2=tangent.cross(e1)
        w=r*max(.012,ps[i][3] if len(ps[i])>3 else 1)
        for j in range(n):
            t=tau*j/n
            nodes.append(p+w*(e1*cos(t)+e2*sin(t)))
    # depth -> -Y is a reflection
    mesh(nodes,connect(n,len(ps)),mat,True)
def relief(x,z):
    u=abs(x)
    def g(a,b,w,h):return exp(-(((u-a)/w)**2+((z-b)/h)**2))
    if ix==1:return 24*g(44,-90,64,48)+15*g(147,-61,61,60)-10*g(95,9,69,52)+9*g(87,61,60,36)
    if ix==2:return 32*g(0,-33,38,75)+30*g(49,-106,85,53)+10*g(130,-44,51,52)-11*g(94,15,63,39)
    if ix==3:return 15*g(133,-77,58,56)+14*g(0,-32,62,71)-9*g(97,13,53,40)
    if ix==4:return 76*g(0,-95,71,76)+20*g(0,-15,38,99)+17*g(104,-63,66,49)-9*g(97,2,60,38)
    if ix==5:return 41*g(0,-16,34,79)+17*g(126,-65,65,45)+21*g(0,-182,53,45)-18*g(86,24,50,48)+14*g(81,79,68,32)
    return 27*g(0,0,47,96)+17*g(95,-13,98,100)
def width(z):
    q=z/hh
    return ww*sqrt(max(.0001,1-q*q))*(1-taper*max(0.,-q)**1.6+(0.04 if ix==1 else .025)*exp(-((q+.22)/.27)**2))
def base(x,z):
    c=sqrt(max(.0001,1-(x/width(z))**2))
    return dd*sqrt(max(0,1-(z/hh)**2))*c+relief(x,z)*c
def face(mat,w=245,h=263,d=225,t=.14,rear=K):
    global ww,hh,dd,taper
    ww=w;hh=h;dd=d;taper=t
    # Varying width, cheekbones, eye depressions and bridge are sculpted in the same surface
    n=96;rows=63
    for side,m in [(1,mat),(-1,rear)]:
        nodes=[]
        for j in range(rows):
            phi=(j/(rows-1)-.5)*pi
            z=h*sin(phi)
            for i in range(n+1):
                a=(i/n-.5)*pi
                x=(width(z)*sin(a) if 0<j<rows-1 else 0)
                nodes.append((x,cos(a)*(d*cos(phi)+relief(x,z)) if side==1 else -cos(a)*d*.905*cos(phi),z))
        mesh(nodes,connect(n+1,rows,False),m,side<0)
    # brass binding and inner piping of the removable mask
    for ed,r,m in [(0,5,G),(-8,3,D),(5,1.6,L)]:
        tube([(width(h*sin(a))* (1 if cos(a)>0 else -1) if abs(cos(a))>.0001 else 0,ed,h*sin(a)) for a in [tau*i/120 for i in range(120)]],r,m,loop=True)
    # Tinted silk securing ribbon, brass clasps and matching piping on the rear cowl
    def strap(a,p,extra=0):
        z=p-9*sin(a)
        return ((width(z)+extra)*cos(a),-sin(a)*(dd*.905*sqrt(1-(z/hh)**2)+extra),z)
    n=56
    band=[];tint=[None,V,V,V,R,N,T][ix]
    for p in [-23,-21,0,21,23]:
        for i in range(n+1):
            band.append(strap(pi*i/n,p,2.5 if abs(p)<22 else -.5))
    mesh(band,connect(n+1,5,False),tint)
    for p in [-19,19]:
        tube([strap(pi*i/n,p,3.5) for i in range(n+1)],2,G,6)
    for p in [-14,14]:
        tube([strap(pi*i/n,p,3.2) for i in range(n+1)],1.08,D,6)
    for s in SIDES:
        for x,z in [(-29,0),(-18,-12),(-18,12)]:
            ball((s*(ww+2),x,z),6,G,10)
        for z in [-69,68]:
            ball((s*width(z),-13,z),(5,10,10),G,14)
def line(points,r,m,y=3,s=1,sub=6,n=7,loop=False,f=None):
    f=f or base
    raw=smooth(points,sub,loop)
    tube([(s*x,f(s*x,z)+y,z,*v) for x,z,*v in (raw[:-1] if loop else raw)],r,m,n=n,loop=loop)
def patch(points,m,y=2,s=1,sub=5,steps=6,bulge=0,r=0,rim=G,f=None,pivot=None,back=False):
    f=f or base
    raw=smooth(points,sub,True)[:-1]
    cx,cz=pivot or tuple(sum(a)/len(raw) for a in zip(*raw))
    nodes=[]
    for j in range(steps+1):
        a=max(j/steps,.001)
        for xx,zz in raw:
            x=s*(cx+a*(xx-cx));z=cz+a*(zz-cz)
            nodes.append((x,f(x,z)+y+bulge*(1-a*a),z))
    area=sum((raw[(k+1)%len(raw)][1]-p[1])*(raw[(k+1)%len(raw)][0]+p[0]) for k,p in enumerate(raw))
    mesh(nodes,connect(len(raw),steps+1),m,(s*area>0)!=back)
    if y>=2:
        # Turn up an actual enamel lip. Tilted angles should never reveal a floating motif.
        last=nodes[-len(raw):]
        foot=[(x,d-y-2,z) for x,d,z in last]
        mesh(foot+last,connect(len(raw),2),m,s*area<0)
    if r:line(points,r,rim,y,s,sub,loop=True,f=f)
def ellipse(x,z,rx,rz,a=0,n=32,power=1):
    def pw(v):return (1 if v>=0 else -1)*abs(v)**power
    return [(x+rx*pw(cos(t))*cos(a)-rz*pw(sin(t))*sin(a),z+rz*pw(sin(t))*cos(a)+rx*pw(cos(t))*sin(a)) for t in [tau*i/n for i in range(n)]]
def disc(x,z,rx,rz,m,y=3,s=1,bulge=3,a=0,r=0,rim=G,f=None,p=1,n=32):
    patch(ellipse(x,z,rx,rz,a,n,p),m,y,s,1,5,bulge,r,rim,f)
def stud(x,z,r,m,y=5,s=1):
    ball((s*x,base(s*x,z)+y,z),r,m,12)
def iris(x,z,rx,rz,s,clr=A,slit=.71,y=10):
    def f0(x1,z1):return base(x1,z1)+y
    disc(x,z,rx,rz,clr,y,s,8,0,1.6,L)
    def f(x1,z1):return f0(x1,z1)+8*(1-((abs(x1)-x)/rx)**2-((z1-z)/rz)**2)
    disc(x,z+1,rx*slit,rz*.91,OB,1.2,s,5,f=f)
    for u,v,rad in ([(-.33,-.17,.16),(.32,-.45,.075)] if ix==3 else [(-.26,.38,.15),(.41,-.23,.09)]):
        xx=s*x+rx*u;zz=z+rz*v
        ball((xx,f(xx,zz)+5,zz),min(rx,rz)*rad,H,12)
def jewels(x,z,rx,rz,s=1,clr=M,y=5):
    patch([(x,z+rz),(x+rx,z),(x,z-rz),(x-rx,z)],clr,y,s,4,4,9,2.7,L)
    stud(x-3,z+rz*.29,2.2,H,y+7,s)
def bell(c,r):
    x,y,z=c
    ball(c,r,G,20)
    tube([(x+r*cos(a),y+r*sin(a),z) for a in [tau*i/24 for i in range(24)]],r*.083,L,loop=True)
    ball((x,y+r*.94,z-r*.42),r*.14,B,12)
    tube([(x,y+r*cos(a),z-r*sin(a)) for a in [.4,.65,.90,1.2,1.5]],r*.06,B)
def ear(points,s,surface,main,inner,fat=17):
    x0=sum(x for x,z in points)/len(points);z0=sum(z for x,z in points)/len(points)
    def f(x,z):return surface(abs(x),z)
    patch(points,main,0,s,7,7,fat,0,G,f)
    patch(list(reversed(points)),main,0,s,7,6,-fat*2,0,G,f,back=True)
    line(points,4,G,0,s,7,loop=True,f=f)
    frame=[(x0+(x-x0)*.746,z0+(z-z0)*.746) for x,z in points]
    patch(frame,inner,fat*.57,s,7,7,fat*.54,3.0,G,f)
    return f


def cat():
    face(W,254,254,221,.06)
    # Pierced ears, cloisonne lining, strings and bells
    for s in SIDES:
        f=ear([(65,200),(124,268),(228,330),(247,244),(235,113),(170,91)],s,
        lambda x,z:94-(z-178)*.39-(x-179)*.44+8*cos((z-190)/60),W,R,24)
        line([(154,211,.2),(181,228,.85),(198,276,.15)],4,L,27,s,f=f)
        line([(187,174,.1),(204,204,1),(216,244,.15)],4,L,27,s,f=f)
        cx=s*243
        tube([(cx+12*cos(t),39+12*sin(t),96+14*sin(t)) for t in [tau*i/20 for i in range(20)]],3.5,L,loop=True)
        tube([(cx,39,79),(s*261,62,56),(s*267,82,26)],4,V,sub=3)
        bell((s*267,84,12),18)
        # Flecks of lacquer on temples
        patch([(165,149),(202,137),(229,74),(202,92),(144,109),(174,126)],R,3,s,5,6,0,1.8,G)
        line([(231,61,.1),(211,72,1),(181,81,.2)],5.5,B,2,s)
        # Polished eyes in inset black wells, winged eyeliner
        disc(100,3,61,56,D,2,s,3,.16,3,G)
        disc(100,3,58,52,B,5,s,7,.16)
        iris(98,2,46,46,s,A,.73,12)
        line([(42,11,.16),(60,41,1),(103,57,1.2),(150,46,.83),(173,54,.03)],5,B,6,s)
        line([(30,8,.13),(46,48,1),(82,72,1.1),(106,75,.14)],5.6,R,3,s)
        disc(89,99,24,12,G,3,s,4,.17,r=1.3,rim=L)
        # lucky red cheek roundels
        disc(150,-74,39,24,P,3,s,2,.36)
        for x,z in [(80,-74),(105,-88),(77,-102)]:
            stud(x,z,3.3,D,2,s)
        for i,(a,b,c) in enumerate([(-63,-49,-26),(-83,-81,-74),(-98,-114,-135)]):
            p=[(110 if i!=2 else 96,a,.25),(168,b,1),(226 if i!=2 else 200,c,.1)]
            line(p,4.6,G,4,s)
        line([(0,-80,.91),(15,-105,1),(47,-114,1),(68,-108,.91),(78,-96,.13)],4.6,B,2,s)
        # Calico temple curls
        line([(39,196,.1),(63,169,1),(82,146,1),(114,148,.5),(110,161,.2)],5,D,3,s)
        line([(0,209,.18),(26,170,1),(56,140,.62),(64,126,.04)],5.6,R,3,s)
    patch([(-31,-56),(-18,-46),(0,-49),(18,-46),(31,-56),(0,-83)],R,5,1,6,7,12,2.2,G)
    line([(-18,-55,.2),(-11,-54,1),(-6,-56,.3)],2,H,16)
    patch([(-31,-114),(0,-88),(31,-114),(25,-131),(0,-145),(-25,-131)],V,1.9,bulge=1.8)
    patch([(-23,-126),(0,-119),(23,-126),(0,-142)],P,5)
    line([(0,-120,1),(0,-136,.12)],1.8,SP,7)
    jewels(0,129,21,32,clr=R,y=4)
    stud(0,80,6,G)
    for s in SIDES:
        line([(8,-172,.16),(43,-177,.65),(84,-155,.91),(100,-160,.4),(91,-176,.1)],3,G,3,s)

def pig():
    face(S,253,257,218,.02)
    for s in SIDES:
        # Fleshy fan ears in gilt bezels
        f=ear([(133,115),(179,196),(289,221),(359,173),(331,131),(295,41),(260,17),(195,67)],s,
            lambda x,z:38+.33*(x-199)+22*sin((z-70)*.033),S,SP,30)
        line([(219,104,.1),(255,122,1),(282,174,.5),(312,178,.02)],7,SG,33,s,f=f)
        line([(220,103,.1),(271,76,1),(295,91,.1)],4,V,33,s,f=f)
        tube([(s*275+25*cos(t),101+12*sin(t),35+31*sin(t)) for t in [tau*i/40 for i in range(40)]],5,G,loop=True)
        bell((s*275,91,-3),13)
        # heavy angular brows and lidded, suspicious eyes
        patch([(42,81),(87,98),(111,95),(155,72),(180,78),(161,60),(127,57),(86,69),(49,58)],B,3,s,6,8,4)
        line([(62,84,.1),(98,91,.82),(141,73,.19)],3,G,7,s)
        disc(100,5,57,44,SP,1,s,3,-.1,2,G)
        disc(100,5,52,39,SW,4,s,5,-.10)
        iris(89,7,31,33,s,O,.78,10)
        patch([(49,11),(78,35),(110,45),(135,32),(154,8),(149,-2),(112,5),(67,6)],S,24.2,s,6,5,3,2.1,SP)
        line([(48,8,.15),(75,9,1),(112,6,1.2),(142,1,1.4),(167,5,.12)],4.3,B,26,s)
        line([(64,-32,.1),(106,-43,1),(146,-28,.06)],3.1,SP,5,s)
        disc(152,-69,42,25,P,2,s,3,.21)
        for i in range(3):
            x=136+13*i
            line([(x,-62,.05),(x-4,-72,.87),(x-6,-82,.02)],2.2,SP,7,s)
        # upturned tusks and mouth corners
        line([(0,-151,.88),(61,-151,1.3),(108,-126,1.2),(129,-103,.14)],5.5,V,3,s)
        line([(111,-113,.1),(134,-104,1),(142,-90,.12)],4,SP,3,s)
        tube([(s*86,base(86,-141)-2,-141,.97),(s*95,base(95,-129)+13,-129,1.05),(s*94,base(94,-100)+10,-99,.67),(s*84,base(84,-74)+19,-74,.018)],15,W,n=16,sub=6)
        line([(47,-169,.10),(82,-157,.7),(106,-133,.02)],3,G,1.9,s)
    # snout carved in three tiers with tapered double nostrils
    ball((0,212,-65),(104,67,71),SP,48)
    def snout(x,z):return 213+67*sqrt(max(.001,1-(x/104)**2-((z+65)/71)**2))
    disc(0,-65,91,58,P,2,1,3,0,2.8,G,f=snout)
    for s in SIDES:
        disc(37,-66,19,29,SP,6,s,1,-.24,2.4,SG,f=snout)
        disc(37,-68,15,23,V,8,s,1,-.24,f=snout)
        disc(36,-71,12,19,B,9,s,1,-.24,f=snout)
    # Tiny magistrate cap, winged jade seal, beads
    ball((0,-8,205),(180,176,102),B,44)
    for z,rx,r in [(217,183,15),(230,182,6),(206,185,6)]:
        tube([(rx*sin(a),rx*.95*cos(a)-6,z-37*cos(a)-22) for a in [tau*i/64 for i in range(64)]],r,V if r==15 else G,loop=True)
    for i in range(8):
        t=tau*i/8
        tube([(180*sin(a)*sin(t),-8+176*sin(a)*cos(t),205+102*cos(a)) for a in [j*.056 for j in range(29)]],2.7,D)
    bell((0,-8,314),21)
    ball((0,182,158),(37,17,38),G,30)
    ball((0,195,158),(23,12,24),M,27)
    ball((-7,206,165),4,H,12)
    for s in SIDES:
        line([(14,123,.1),(41,138,.81),(64,129,.7),(61,117,.1)],3.1,G,3,s)
        line([(16,-190,.1),(48,-181,1),(69,-186,.1)],2.1,G,4,s)



def fox():
    face(W,243,273,221,.38)
    for s in SIDES:
        f=ear([(59,187),(120,262),(239,382),(257,287),(239,108),(193,54),(100,124)],s,
            lambda x,z:103-(z-179)*.34-(x-166)*.36+5*sin(z/38),R,V,23)
        line([(148,188,.07),(198,236,1.2),(222,303,.1)],7,G,28,s,f=f)
        line([(178,157,.02),(215,202,1),(220,249,.1)],4,W,28,s,f=f)
        # vermilion wing, chased gold piping with an ivory aperture
        patch([(36,10),(57,77),(109,108),(155,104),(203,134),(195,71),(158,28),(91,10)],R,4,s,6,8,3,2.6,G)
        line([(32,30,.08),(55,107,.95),(118,133,1),(145,173,.10)],6,R,4,s)
        line([(51,51,.15),(89,85,.85),(147,87,1.08),(181,99,.1)],4.2,W,11,s)
        # kohl almond lenses
        patch([(34,-20),(72,14),(123,40),(163,44),(191,63),(168,15),(108,-24),(65,-28)],B,11,s,6,7,5,2,G)
        patch([(50,-17),(96,14),(152,29),(117,0),(74,-20)],A,18,s,6,5,2)
        line([(48,-18,.10),(115,12,.42),(162,32,.07)],2.5,L,21,s)
        line([(94,-10,.10),(98,1,1),(103,16,.08)],5,B,23,s)
        stud(95,8,3.4,H,25,s)
        # brushstroke cheek flames
        line([(64,-40,.05),(123,-44,.72),(179,-13,.89),(212,38,.1)],8,G,5,s)
        patch([(67,-58),(126,-60),(184,-35),(211,-7),(197,-52),(158,-78),(128,-77),(104,-83),(87,-81)],R,4,s,6,6,2,1.7,G,pivot=(147,-64))
        line([(83,-73,.03),(105,-95,1.25),(142,-100,.95),(179,-84,.09)],6.2,R,3,s)
        line([(40,-152,.05),(106,-129,.96),(125,-133,.12)],3,G,4,s)
        # long lacquer tassels on filigree temple clasp
        cx=s*239
        tube([(cx-9*s,41,20),(cx+10*s,55,-9),(cx+9*s,58,-53)],3,R,sub=3)
        tube([(cx+9*s+27*cos(t),59+7*cos(t),-65+27*sin(t)) for t in [tau*i/40 for i in range(40)]],3.6,G,loop=True)
        ball((cx+9*s,57,-53),14,G,14)
        ball((cx+9*s,59,-75),9,M,12)
        ball((cx+9*s,59,-97),(11,11,9),G,16)
        tube([(cx+9*s,59,-97,.40),(cx+5*s,58,-127,.82),(cx+5*s,54,-172,1),(cx+12*s,52,-184,.10)],16,R,n=16,sub=5)
        for k in (-1,0,1):
            tube([(cx+(9+k*3)*s,66,-98),(cx+(4+k*8)*s,69,-149),(cx+(10+k*10)*s,60,-178)],1.3,G,sub=4)
        line([(0,-143,.7),(0,-164,.83),(28,-174,.88),(66,-162,1.1),(82,-149,.05)],3.7,B,4,s)
        line([(13,229,.03),(31,195,.62),(28,160,.95),(12,118,.06)],7,R,3,s)
    jewels(0,89,25,51,clr=R)
    jewels(0,154,11,24,clr=G)
    for z,r in [(10,5),(-7,3.5),(-21,2)]:
        stud(0,z,r,R)
    patch([(-30,-116),(-26,-103),(0,-102),(26,-103),(30,-116),(0,-149)],B,6,1,6,6,13,2.4,G)
    line([(-20,-113,.05),(-13,-109,.88),(3,-108,.1)],2.5,G,17)
    patch([(-22,-185),(0,-194),(22,-185),(0,-205)],R,4)
    stud(0,-215,4,G)

def sage():
    face(O,243,265,218,.20)
    # Implied copper mane and shell ears
    for s in SIDES:
        ball((s*239,4,-10),(79,45,88),D,32)
        ball((s*254,33,-9),(60,23,69),G,28)
        ball((s*256,40,-10),(51,20,59),SP,28)
        tube([(s*224,55,-10,.3),(s*265,62,-26,.98),(s*284,59,4,.9),(s*261,60,26,.76),(s*244,64,12,.2)],6.5,L,n=10,sub=5)
        ball((s*277,43,-74),10,G,12)
        for j in range(3):
            z=79-j*45
            tube([(s*171,70,z+42,.20),(s*214,76,z,1.02),(s*236,69,z-53,.84),(s*258,63,z-59,.02)],31,D if j==1 else O,n=12,sub=6)
            tube([(s*184,96,z+38,.03),(s*219,102,z,1.1),(s*248,91,z-54,.2)],3,G,sub=4)
    # heart-shaped white stage make-up
    patch([(-194,83),(-152,137),(-81,136),(0,78),(81,136),(152,137),(194,83),(193,-19),(158,-98),(123,-166),(66,-216),(0,-231),(-66,-216),(-123,-166),(-158,-98),(-193,-19)],SG,4,1,5,13,0,5,G)
    patch([(-181,58),(-122,105),(-60,89),(0,51),(60,89),(122,105),(181,58),(168,-15),(106,-42),(66,-81),(0,-88),(-66,-81),(-106,-42),(-168,-15)],R,8,1,5,10,0,2.2,V)
    for s in SIDES:
        patch([(35,7),(77,26),(130,37),(161,60),(160,20),(139,-4),(91,-18),(65,-9)],W,12,s,6,6,4,4.5,B)
        disc(93,7,24,24,B,18,s,3)
        iris(91,7,20,23,s,A,.62,20)
        # mask brow sweep
        line([(20,22,.22),(58,42,.96),(108,62,1),(156,92,.63),(182,122,.08)],14,B,15,s)
        line([(22,28,.1),(63,52,1),(118,75,.68),(153,97,.21)],3.5,L,23,s)
        line([(60,-21,.12),(113,-24,1),(171,9,.05)],5.5,V,14,s)
        line([(78,-45,.1),(112,-59,.97),(154,-45,1.37),(174,-26,.05)],6,R,8,s)
        line([(88,-60,.14),(106,-84,1),(147,-68,.05)],4,G,8,s)
        line([(0,-49,.36),(20,-39,.89),(40,-48,.91),(18,-62,.77),(8,-60,.08)],5.2,V,12,s)
        line([(7,-62,.1),(20,-56,1),(29,-55,.15)],4,B,17,s)
        # Grinning arch
        line([(0,-149,.88),(48,-145,1),(89,-125,1.1),(112,-93,.07)],7,V,8,s)
        line([(0,-145,.90),(49,-139,1),(91,-122,.2)],4.9,B,11,s)
        line([(87,-100,.1),(107,-99,1),(122,-115,.15)],3.1,D,7,s)
        line([(11,-178,.09),(32,-177,.57),(76,-160,1),(111,-124,.1)],3.6,G,7,s)
        line([(12,-200,.2),(37,-193,1),(46,-188,.15)],2.3,R,7,s)
        line([(139,153,.01),(151,184,.95),(126,220,.03)],9,D,3,s)
    jewels(0,8,9,29,clr=L,y=13)
    # beaten-metal headband, stepped ribbon and auspicious spiral front
    for off,r,m in [(0,18,G),(16,3,L),(-17,3,D),(5,2,L)]:
        tube([(215*sin(a),199*cos(a),127+17*cos(a)+off) for a in [tau*i/70 for i in range(70)]],r,m,n=10,loop=True)
    for s in SIDES:
        tube([(0,207,149,.7),(s*31,215,191,.92),(s*79,203,204,1.05),(s*103,180,172,1),(s*77,200,142,.92),(s*49,213,163,.72),(s*68,205,171,.6)],10,L,n=12,sub=6)
        tube([(s*75,184,133,.22),(s*123,170,133,.85),(s*173,118,149,.87),(s*232,69,196,.06)],12,G,n=11,sub=5)
    ball((0,211,139),(32,14,37),D,24)
    ball((0,220,139),(24,14,29),L,24)
    ball((0,232,139),(17,11,23),R,24)
    ball((-5,241,148),3,H,12)
    for i in range(-2,3):
        sx=i*40;h=323-abs(i)*29
        tube([(sx,-12,197,.22),(sx,-26,241,.99),(sx+15,-39,h-24,.55),(sx+48,-76,h,.05)],48,O if i%2 else D,n=16,sub=7)
        tube([(sx,9,218,.09),(sx+7,24,252,.92),(sx+23,-19,h-18,.41),(sx+48,-71,h,.03)],4.5,G,n=6,sub=5)


def fool():
    face(W,216,274,230,.23)
    # asymmetric harlequin eye diamonds, painted enamel
    for s in SIDES:
        k=1 if s>0 else 0
        ink=R if k else N
        patch([(92,161),(113,80),(165,13),(126,-44),(106,-114),(69,-38),(26,19),(70,93)],ink,3,s,6,8,2,3,G)
        for z,w in [(102,12),(-52,10),(-132,6)]:
            jewels(96 if z>0 else 107,z,w,w*1.55,s,N if k else R,9 if z>-103 else 4)
        # ivory aperture, playful gaze
        etop=52 if k else 62
        eye=[(34,12),(60,etop-7),(91,etop),(124,etop-18),(144,18),(124,-2),(79,-14),(47,-8)]
        patch(eye,SW,12,s,6,6,5,5,B)
        line([(36,16,.1),(63,etop-4,.84),(98,etop,1),(131,etop-22,.91),(159,42,.06)],7,B,14,s)
        iris(90+7*s,18,27,30,s,T,.73,18)
        # arches and scallops
        dz=19 if k else 0
        line([(34,77+dz,.1),(60,111+dz,.89),(98,127+dz,1.2),(134,110+dz,.5),(147,90+dz,.06)],7.6,B,15,s)
        line([(30,98+dz,.02),(67,132+dz,1),(102,138+dz,.05)],3.6,G,5,s)
        line([(149,-11,.12),(162,4,.94),(181,2,.96),(191,-14,.83),(174,-26,.49),(166,-15,.16)],3.5,G,6,s)
        disc(155,-71,25,25,R,5,s,6,0,2,G)
        stud(147,-65,3.2,H,11,s)
        for u,v in [(18,53),(0,65),(-11,62)]:stud(144+u,v,3.5,G,4,s)
        # bronze temple rivets
        for z in [-86,0,86]:
            stud(width(z)*.93,z,6.6,G,2,s)
    ball((0,265,-31),(48,46,44),R,36)
    ball((-16,303,-16),(6,4,6),H,12)
    # cocked smile with inlaid gold lip
    patch([(-115,-101),(-81,-125),(-23,-122),(0,-128),(26,-119),(86,-109),(113,-83),(95,-121),(41,-159),(-20,-173),(-78,-150)],R,5,1,6,8,5,2,G,pivot=(0,-138))
    line([(-115,-101,.12),(-74,-131,1.1),(-20,-140,1.22),(27,-136,1.43),(87,-117,1.1),(113,-83,.15)],5.8,B,12)
    line([(-58,-146,.1),(-10,-160,1),(29,-150,.1)],2.1,P,12)
    jewels(0,-205,10,16,clr=V)
    # satin cap with gold piping and bells
    ball((0,-17,184),(232,219,133),V,42)
    for off,r,m in [(0,22,N),(19,5,G),(-20,5,G),(-5,1.7,L)]:
        tube([(228*sin(a),207*cos(a)-16,165+30*cos(a)+off) for a in [tau*i/76 for i in range(76)]],r,m,n=10,loop=True)
    for i in range(21):
        a=tau*i/21
        ball((249*sin(a),229*cos(a)-16,168+30*cos(a)),7.2,L,12)
    for i in range(3):
        s=[1,1,-1][i]
        ctrls=[
            [(0,4,194,101),(0,16,288,83),(-24,31,355,62),(-70,56,397,33),(-114,67,365,5)],
            [(108,5,209,98),(171,10,293,90),(254,20,334,64),(317,45,299,37),(337,67,228,5)],
            [(112,-13,212,95),(195,-9,283,79),(269,4,276,58),(330,24,225,29),(328,34,154,6)]
        ][i]
        path=smooth(ctrls,6)
        n=36
        # key the piping to the curved axis of each hat point
        nodes=[]
        for k,(x,y,z,r) in enumerate(path):
            px,_,pz,_=path[max(0,k-1)]
            nx,_,nz,_=path[min(len(path)-1,k+1)]
            a=atan2(nz-pz,nx-px)
            for j in range(n):
                theta=tau*j/n
                nodes.append((s*(x+sin(a)*r*sin(theta)),y+r*cos(theta),z-cos(a)*r*sin(theta)))
        faces0=connect(n,len(path))
        for b in range(6):
            polys=[poly for j,poly in enumerate(faces0) if (j%n)//6==b]
            mesh(nodes,polys,(R if i==1 else N if i==2 else V) if b%2 else (V if i==1 else T if i==2 else R),s<0)
            tube(nodes[b*6::n],2.5,G,n=6)
        ex,ey,ez,_=path[-1]
        bell((ex*s,ey,ez-13),23)
        tube([(s*ex,ey,ez+5),(s*ex,ey,ez-7)],5,L)

def owl():
    face(N,258,265,216,.20)
    # sweeps of layered cheek feathers
    for s in SIDES:
        for j in range(4):
            x=179-32*j
            z=-83-30*j
            p=[(x-25,z+33),(x+9,z+31),(x+22,z+15),(x+5,z-24),(x-16,z-37),(x-23,z-7)]
            patch(p,T if j%2 else N,3,s,4,5,3,2,G)
            line([(x,z+21,.1),(x-1,z,1),(x-12,z-23,.10)],3.3,L,8,s)
        # ornamental plumage 
        for i,(x,z,h,w,a) in enumerate([(217,138,173,52,-.56),(154,198,187,50,-.36),(93,205,191,42,-.21)]):
            centre=Vector((s*x,z));axis=Vector((-s*sin(a),cos(a)));right=Vector((s*cos(a),sin(a)))
            p=[]
            for v,u in [(1,0),(.74,1),(.40,.85),(0,.30),(-.44,.08),(-.02,-.45),(.53,-1),(.83,-.71)]:
                xx,zz=centre+axis*v*h+right*u*w
                p.append((s*xx,zz))
            def f(X,Z):return 52-.33*(Z-z)+26*sin((Z-z)/77)-.19*(abs(X)-x)
            patch(p,T if i!=1 else N,0,s,5,6,14,3,G,f=f)
            patch(list(reversed(p)),N,0,s,5,6,-12,f=f,back=True)
            def local(u,v):
                xx,zz=centre+axis*v*h+right*u*w
                return (s*xx,zz)
            line([(*local(0,v),w0) for v,w0 in [(-.04,.1),(.28,1),(.47,.83),(.80,.01)]],3.1,G,15,s,f=f)
            ex,ez=local(0,.67)
            disc(ex,ez,w*.58,w*.94,G,17,s,1,a,1.8,L,f=f)
            disc(ex,ez,w*.48,w*.81,M,19,s,2,a,f=f)
            disc(ex,ez,w*.33,w*.56,N,22,s,3,a,1.8,L,f=f)
            disc(ex,ez,w*.13,w*.23,T,26,s,2,a,f=f)
            for j in range(3):
                line([(*local(.06,.35-.08*j),.14),(*local(.35,.41-.085*j),1),(*local(.75-.1*j,.48-.08*j),.06)],2,L,13,s,f=f)
        # Lens and art deco bezel
        disc(110,-4,116,115,T,3,s,4,.08,4,G)
        disc(112,-7,100,99,N,9,s,8,0,6,D)
        disc(110,-5,92,91,OB,17,s,6,0,4,L)
        disc(109,-5,79,78,O,25,s,4,0,3,G)
        iris(104,-5,72,70,s,A,.77,30)
        # side etched flutes
        for j in range(17):
            t=(j/16*1.18-.96)*pi
            a,b=99,110
            line([(112+a*cos(t),-5+a*sin(t),.37),(112+b*cos(t),-5+b*sin(t),1)],2.5,L,11,s,sub=2,n=5)
        # long metallic bird brows
        patch([(11,55),(54,107),(131,159),(187,142),(159,104),(108,79),(46,64)],G,32,s,6,7,7,2,L)
        line([(16,61,.1),(78,105,.94),(126,132,1),(177,145,.15)],5,N,40,s)
        line([(22,54,.02),(84,86,.92),(156,106,1.33),(221,109,.17)],10,G,25,s)
        line([(41,160,.1),(67,192,1),(72,233,.23)],6,L,5,s)
    # beak hinged on bridge, with inlaid cerulean gem
    sweep=smooth([(12,3,251),(-31,33,308),(-55,44,330),(-98,31,317),(-143,11,277),(-157,.08,250)],5)
    bill=[]
    n=32
    for z,r,y in sweep:
        for j in range(n):
            a=tau*j/n
            depth=base(0,z)-5
            bill.append((sin(a)*r,depth+(y-depth)*max(0,cos(a))**1.8+min(0,cos(a))*25,z))
    mesh(bill,connect(n,len(sweep)),G,True)
    tube([(0,y,z,max(.05,r/44)) for z,r,y in sweep],3,L,n=8)
    for s in SIDES:
        tube([(s*.74*r,base(0,z)-5+(y-base(0,z)+5)*.492,z,max(.05,r/44)) for z,r,y in sweep],2.5,D,n=6)
    jewels(0,162,33,60,clr=M,y=8)
    jewels(0,77,16,27,clr=G,y=9)
    jewels(0,-186,21,33,clr=T,y=4)
    stud(0,237,8,G)

def preview(objects):
    # Local neutral studio for checking profile, craft and highlights, no gameplay output.
    for j,obj in enumerate(objects):
        cols=min(len(objects),3);rows=(len(objects)+cols-1)//cols
        obj.location.x=(j%cols-(cols-1)/2)*.875
        obj.location.z=-(j//cols-(rows-1)/2)*.91
        obj.rotation_euler.z=(-1 if j%cols==2 else 1 if j%cols==0 else 0)*.20
        obj.rotation_euler.x=-.07
        if "side" in sys.argv:obj.rotation_euler.z=1.03
        if "back" in sys.argv:obj.rotation_euler.z=2.5
    scene.world=bpy.data.worlds.new("Showroom")
    scene.world.use_nodes=True
    scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.035,.049,.064,1)
    scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.6
    def light(x,y,z,power,c,size):
        lamp=bpy.data.lights.new("Silk",'AREA')
        lamp.energy=power;lamp.color=c;lamp.shape='DISK';lamp.size=size
        ob=bpy.data.objects.new('Softbox',lamp)
        scene.collection.objects.link(ob)
        ob.location=x,y,z
        ob.rotation_euler=(Vector((0,0,0))-ob.location).to_track_quat('-Z','Y').to_euler()
    light(-2,-2.4,3,300,(1,.84,.74),2)
    light(2,-2,1,160,(.77,.85,1),1.2)
    light(-1,1.6,2.2,390,(1,.72,.37),1.3)
    light(0,-3,-1.8,62,(1,.93,.90),1.6)
    camera=bpy.data.cameras.new("Camera")
    camera.type='ORTHO';camera.ortho_scale=max(.89*cols,.94*rows)
    scene.camera=bpy.data.objects.new("Camera",camera)
    scene.collection.objects.link(scene.camera)
    scene.camera.location=(0,-4,.08)
    scene.camera.rotation_euler=(pi/2,0,0)
    scale=700 if 'quality' in sys.argv else 550
    scene.render.resolution_x=cols*scale
    scene.render.resolution_y=rows*int(scale*.94/.89)
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.render.filepath=str(QA/(('side_' if 'side' in sys.argv else ('back_' if 'back' in sys.argv else 'preview_'))+''.join(str(i) for i in picks)+'.png'))
    scene.render.engine='CYCLES'
    scene.cycles.samples=8 if 'quality' in sys.argv else 4;scene.cycles.use_denoising=True
    scene.cycles.max_bounces=3
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    bpy.ops.render.render(write_still=True)
def run():
    global picks
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    picks=[int(a) for a in args if a.isdigit()] or [1,2,3,4,5,6]
    objects=[]
    for i in picks:
        start(i)
        globals()[['','cat','sage','pig','fox','fool','owl'][i]]()
        objects.append(finish())
    if "preview" in args:preview(objects)

run()
