shader_type sky;
uniform int weather = 0;
uniform vec2 cloud_offset = vec2(0.0);
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void sky() {
	float h = max(EYEDIR.y,0.0);
	vec3 col = mix(vec3(0.64,0.78,0.82),vec3(0.14,0.37,0.62),pow(h,0.45));
	vec2 coord = EYEDIR.xz/max(0.14,h)*2.7+vec2(7.2,2.8);
	if (!AT_CUBEMAP_PASS) { coord += cloud_offset; }
	float clouds=noise(coord)*0.52+noise(coord*2.1)*0.27+noise(coord*4.2)*0.14+noise(coord*8.4)*0.07;
	float cover = weather == 2 ? 0.13 : (weather == 1 ? 0.09 : 0.0);
	float c=smoothstep(0.50-cover,0.72-cover,clouds)*smoothstep(0.06,0.29,h);
	col=mix(col,mix(vec3(0.66,0.72,0.76),vec3(0.96,0.94,0.85),smoothstep(0.55,0.8,clouds)),c*0.9);
	if (weather == 1 || weather == 2) { col = mix(col, vec3(0.42,0.50,0.57), weather == 2 ? 0.75 : 0.45); }
	if (weather == 3) { col = mix(col, mix(vec3(0.96,0.56,0.34),vec3(0.22,0.30,0.53),pow(h,0.35)),0.68); }
	if (weather == 4) { col = mix(vec3(0.12,0.17,0.24),vec3(0.025,0.045,0.105),pow(h,0.45)); }
	if (LIGHT0_ENABLED && weather != 2 && weather != 1 && weather != 4) {
		float s=max(dot(EYEDIR,LIGHT0_DIRECTION),0.0);
		col+=vec3(0.9,0.55,0.23)*pow(s,36.0)*0.32;
		col+=vec3(2.5,2.0,1.3)*smoothstep(0.9993,0.99985,s);
	}
	COLOR=mix(vec3(0.37,0.47,0.42),col,smoothstep(-0.18,0.02,EYEDIR.y));
}
