shader_type canvas_item;
// 潮屿叠境 · 轻量电影感覆盖层：柔和暖光、暗角与极细纸纹颗粒。
// 纯屏幕空间后处理，不改变任何玩法画面的颜色读取，兼容 GL Compatibility / Web。

uniform float vignette_strength : hint_range(0.0, 1.0) = 0.34;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.035;
uniform float warm_strength : hint_range(0.0, 0.4) = 0.11;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(0.95, 1.0);
	vec2 sp = vec2(p.x * 0.93, p.y);
	float d = length(sp);
	float vig = smoothstep(0.64, 1.46, d) * vignette_strength;
	float sun = (1.0 - smoothstep(0.0, 0.82, length(sp - vec2(-0.46, -0.60)))) * warm_strength;
	float grain = (hash21(FRAGCOORD.xy + vec2(floor(TIME * 8.0))) - 0.5) * grain_strength;
	float a = clamp(vig + sun * 0.42 + max(grain, 0.0), 0.0, 0.7);
	vec3 col = mix(vec3(1.0, 0.87, 0.64), vec3(0.03, 0.12, 0.15), clamp(vig / max(vignette_strength, 0.001), 0.0, 1.0));
	COLOR = vec4(col, a);
}
