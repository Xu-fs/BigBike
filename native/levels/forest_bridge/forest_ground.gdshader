shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment() {
	float patch=noise(world.xz*0.28)*0.65+noise(world.xz*1.1)*0.35;
	float grain=hash(floor(world.xz*28.0));
	float close_detail=1.0-smoothstep(16.0,65.0,length(VERTEX));
	ALBEDO=COLOR.rgb*(0.72+patch*0.44+(grain-0.5)*0.17*close_detail);
	ROUGHNESS=1.0;
}
