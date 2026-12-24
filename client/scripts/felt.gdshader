shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
varying vec3 local;
void vertex(){local=VERTEX;}
float hash(vec2 p){
 vec3 a=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);
}
void fragment(){
 vec2 p=local.xz*vec2(1.,1.623);
 float radius=length(p)/2.72;
 float fuzz=hash(floor(p*473.));
 float thread=sin(p.x*450.+p.y*480.)*.016;
 vec3 dye=mix(vec3(.01,.108,.098), vec3(.004,.032,.034), smoothstep(.3,1.05,radius));
 ALBEDO=dye*(.94+.13*fuzz+thread);
 ROUGHNESS=.89;
 SPECULAR=.19;
}
