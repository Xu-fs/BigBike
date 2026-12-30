shader_type spatial;
varying vec3 world;
uniform float gravel = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
void vertex(){ world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){
	float grain=hash(floor(world.xz*mix(48.0,17.0,gravel)));
	float patch=sin(world.x*1.7+sin(world.z*0.82))*sin(world.z*2.2+world.x*0.5);
	ALBEDO=COLOR.rgb*(0.83+grain*(0.22+gravel*0.17)+patch*0.08);
	ROUGHNESS=0.92;
}
