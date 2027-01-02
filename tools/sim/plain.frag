#version 330
in vec3 way;
in vec2 at;
out vec4 colour;
uniform sampler2D Texture;
uniform vec3 AmbientColour;
uniform vec3 Light0Direction;
uniform vec3 Light0Colour;
void main()
{
	vec4 skin = texture(Texture, at);
	// see-through as a fine grid of dots, so what stands behind shows between them
	ivec2 p = ivec2(gl_FragCoord.xy) & 3;
	int order[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	if(skin.a < 0.01 || skin.a < (float(order[p.y * 4 + p.x]) + 0.5) / 16.0)
		discard;
	colour = vec4(skin.rgb * min(AmbientColour + Light0Colour * abs(dot(normalize(way), normalize(Light0Direction))), vec3(1.0)), 1.0);
}
