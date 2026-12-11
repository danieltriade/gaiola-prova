// Material PS1 da Gaiola: luz por vértice, jitter de vértice na grade de 320x240,
// textura afim (sem correção de perspectiva), neblina por vértice e dithering 4x4
// com cor de 15 bits. g_ps1 = 0 desliga o efeito (comparação, tecla F2).
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform float emissive = 0.0;
uniform float hit_flash = 0.0;
// redes do .glb balançando (pêndulo em torno da linha dos ganchos, em X)
uniform float sway = 0.0;  // ângulo máximo em radianos (0 = parado)
uniform float sway_hang_y = 2.21;
uniform vec4 sway_boost_a = vec4(0.0);  // x0, z0, x1, z1: rede com vulto, balança mais
uniform vec4 sway_boost_b = vec4(0.0);
uniform float sway_boost = 1.0;

global uniform vec3 g_lamp_pos;
global uniform vec4 g_lamp_color;
global uniform vec3 g_lamp2_pos;
global uniform vec4 g_lamp2_color;
global uniform vec3 g_lamp3_pos;
global uniform vec4 g_lamp3_color;
global uniform vec3 g_spot_pos;
global uniform vec4 g_spot_color;
global uniform vec4 g_spot_dir;
global uniform vec3 g_player_pos;
global uniform float g_flash;
global uniform vec4 g_ambient;
global uniform vec4 g_fog_color;
global uniform vec2 g_fog_range;
global uniform vec2 g_snap_res;
global uniform float g_ps1;

varying vec3 v_light;
varying float v_fog;
varying vec3 v_aff;

const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

float sway_in(vec4 r, vec3 p) {
	return (p.x > r.x && p.x < r.z && p.z > r.y && p.z < r.w) ? 1.0 : 0.0;
}

void vertex() {
	if (sway > 0.0) {
		vec3 mp = VERTEX;
		float side = floor(mp.x * 0.8 + 0.5);
		float seg = floor(mp.z / 2.8);
		float ph = side * 2.1 + seg * 1.7;
		float boost = mix(1.0, sway_boost, max(sway_in(sway_boost_a, mp), sway_in(sway_boost_b, mp)));
		float ang = sway * boost * (sin(TIME * (0.9 + 0.15 * boost) + ph) + 0.3 * sin(TIME * 2.3 + ph * 1.3));
		VERTEX.x += (sway_hang_y - mp.y) * ang;
	}
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// luz do gabarito do Diretor de Arte: |N.L| / (1 + (d / raio)^2), em espaço sRGB
	vec3 L = g_lamp_pos - wpos;
	float dl = max(length(L), 0.001);
	float lamp = abs(dot(wn, L / dl)) / (1.0 + pow(dl / g_lamp_color.a, 2.0));
	vec3 L2 = g_lamp2_pos - wpos;
	float dl2 = max(length(L2), 0.001);
	float lamp2 = abs(dot(wn, L2 / dl2)) / (1.0 + pow(dl2 / g_lamp2_color.a, 2.0));
	vec3 L3 = g_lamp3_pos - wpos;
	float dl3 = max(length(L3), 0.001);
	float lamp3 = abs(dot(wn, L3 / dl3)) / (1.0 + pow(dl3 / g_lamp3_color.a, 2.0));
	vec3 LS = g_spot_pos - wpos;
	float dls = max(length(LS), 0.001);
	vec3 lds = LS / dls;
	float cone = pow(clamp((dot(-lds, g_spot_dir.xyz) - g_spot_dir.w) / max(1.0 - g_spot_dir.w, 0.001), 0.0, 1.0), 0.7);
	float spot = abs(dot(wn, lds)) / (1.0 + pow(dls / g_spot_color.a, 2.0)) * cone;
	vec3 P = g_player_pos + vec3(0.0, 1.4, 0.0) - wpos;
	float dp = max(length(P), 0.001);
	float facing = max(dot(wn, P / dp), 0.0);
	float fl = g_flash * facing * clamp(1.0 - dp / 7.0, 0.0, 1.0);
	vec3 light = g_ambient.rgb + g_lamp_color.rgb * lamp + g_lamp2_color.rgb * lamp2 + g_lamp3_color.rgb * lamp3 + g_spot_color.rgb * spot + vec3(1.8, 1.4, 0.8) * fl;
	v_light = mix(light, vec3(1.2), emissive) + vec3(hit_flash);
	vec4 vpos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v_fog = clamp((-vpos.z - g_fog_range.x) / max(g_fog_range.y - g_fog_range.x, 0.01), 0.0, 1.0);
	vec4 clip = PROJECTION_MATRIX * vpos;
	if (g_ps1 > 0.5 && clip.w > 0.0) {
		vec2 hr = g_snap_res * 0.5;
		clip.xy = round(clip.xy / clip.w * hr) / hr * clip.w;
	}
	POSITION = clip;
	float w = g_ps1 > 0.5 ? clip.w : 1.0;
	v_aff = vec3(UV * uv_scale * w, w);
}

void fragment() {
	vec2 uv = v_aff.xy / v_aff.z;
	vec4 t0 = texture(tex, uv);
	// recorte: alfa baixo ou magenta (convenção do Diretor de Arte para vazado)
	bool magenta = t0.r > 0.6 && t0.b > 0.6 && t0.g < 0.35 && t0.r - t0.g > 0.45;
	vec4 t = t0 * tint;
	if (t.a < 0.5 || magenta) {
		discard;
	}
	// como o gabarito: cor da textura (sRGB) x luz, neblina e 15 bits com dither.
	// A saída vai em sRGB direto (o renderizador Compatibility não reconverte aqui).
	vec3 s = pow(t.rgb, vec3(1.0 / 2.2)) * v_light;
	s = mix(s, g_fog_color.rgb, v_fog);
	if (g_ps1 > 0.5) {
		ivec2 p = ivec2(FRAGCOORD.xy) % 4;
		float b = BAYER[p.y * 4 + p.x] / 16.0 - 0.5;
		s = floor(clamp(s, 0.0, 1.0) * 31.0 + 0.5 + b) / 31.0;
	}
	vec3 c = clamp(s, 0.0, 1.0);
	ALBEDO = c;
}
