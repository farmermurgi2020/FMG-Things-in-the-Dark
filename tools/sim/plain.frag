#version 330
in vec3 way;
in vec2 at;
out vec4 colour;
uniform sampler2D Texture;
uniform vec3 AmbientColour;
uniform vec3 Light0Direction;
uniform vec3 Light0Colour;
struct GBuffer { vec4 albedo; vec4 normal; vec4 light; vec4 velocity; };
//LIVE
void main()
{
	vec4 skin = texture(Texture, at);
	// see-through as a fine grain, so what stands behind shows in between
	if(skin.a < 0.01 || skin.a < 0.99 && skin.a <= fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))))
		discard;
	GBuffer g = GBuffer(vec4(skin.rgb, 31.0 / 255.0), vec4(0.0), vec4(0.0), vec4(0.0));
	addon(g);
	colour = vec4(g.albedo.rgb * (g.albedo.a > 0.2 ? vec3(1.0) : min(AmbientColour + Light0Colour * abs(dot(normalize(way), normalize(Light0Direction))), vec3(1.0))), 1.0);
}
