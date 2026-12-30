shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform bool falling = false;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	float wave = sin(p.x*1.1+p.y*0.7+TIME*1.8)*0.5+sin(p.x*0.35-p.y*2.5-TIME*1.5)*0.5;
	float streak = sin(p.x*0.4+p.y*6.5+TIME*2.1+sin(p.x*0.9))*0.5+0.5;
	float foam = smoothstep(0.97,1.0,streak)*smoothstep(0.1,0.6,wave);
	vec3 color = mix(vec3(0.055,0.24,0.25),vec3(0.18,0.46,0.43),wave*0.5+0.5);
	if (falling) {
		float edge = 0.026 + 0.026*sin(UV.y*20.0+TIME*3.0)+0.015*sin(UV.y*47.0-TIME*4.0);
		if (UV.x < edge || UV.x > 1.0-edge) { discard; }
		float bands = sin(UV.x*105.0+sin(UV.y*24.0+TIME*4.0)*1.6)*0.5+0.5;
		float flow = sin(UV.y*50.0-TIME*13.0+UV.x*6.0)*0.5+0.5;
		foam = clamp(bands*0.5+flow*0.45+pow(UV.y,4.0)*0.6,0.0,1.0);
		color = vec3(0.22,0.50,0.49);
	}
	ALBEDO = mix(color,vec3(0.70,0.85,0.79),foam*0.75);
	ROUGHNESS = 0.19 + foam*0.65;
	METALLIC = 0.18;
	NORMAL_MAP = vec3(0.5+wave*0.055,0.5+streak*0.045,1.0);
}
