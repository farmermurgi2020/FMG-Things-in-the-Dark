#version 330
// A plain lit body, to look at what Project Viewpoint can show of the Mimic: the mesh, the bones and the skin, nothing else. Only for tools/sim/shade.sh.
layout (location = 0) in vec3 vertex;
layout (location = 1) in vec3 normal;
layout (location = 2) in vec4 boneWeights;
layout (location = 3) in vec4 boneIndices;
layout (location = 4) in vec2 uv;
out vec3 way;
out vec2 at;
uniform mat4 ModelViewProjection;
uniform mat4 MatrixPalette[60];
void main()
{
	mat4 m = mat4(0.0);
	for(int i = 0; i < 4; i++)
		m += MatrixPalette[int(boneIndices[i])] * boneWeights[i];
	way = (m * vec4(normal, 0.0)).xyz;
	at = uv;
	gl_Position = ModelViewProjection * vec4((m * vec4(vertex, 1.0)).xyz, 1.0);
}
