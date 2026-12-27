#version 330
// FMG Things in the Dark: the Mimic's body (from the game's basicEffect.vert) and the void round it. Written into the mod by
// tools/make-mimic-probe-body.js. A point with u from 2 belongs to the void: u - 2 = how far it rises, v = its own number. From 4 on: the
// pool on the ground, which stays flat under its hips whatever the body does.

layout (location = 0) in vec4 vertex;
layout (location = 1) in vec4 normal;
layout (location = 2) in vec4 boneWeights;
layout (location = 3) in vec4 boneIndices;
layout (location = 4) in vec2 uv;

out vec3 vertColour;
out vec3 vertNormal;
out vec2 texCoords;
out vec3 theVoid;                     // is it the void (0 no, 1 round the body, 2 the pool), how far up a shred, a clock

uniform mat4 ModelViewProjection;
uniform float targetDepth = 0.5;
uniform float DepthBias;
uniform mat4 MatrixPalette[60];
uniform vec2 UVScale = vec2(1,1);
uniform float HighResDepthMultiplier = 0.0;
uniform float FinalScale = 1.0;

void main()
{
	vec4 position = vec4(vertex.xyz, 1.0);
	vec4 normal = vec4(normal.xyz, 0.0);

	texCoords = uv * UVScale.xy;
	theVoid = vec3(0.0);

	mat4 boneEffect = mat4(0.0);
	if(boneWeights.x > 0.0)
		boneEffect += MatrixPalette[int(boneIndices.x)] * boneWeights.x;
	if(boneWeights.y > 0.0)
		boneEffect += MatrixPalette[int(boneIndices.y)] * boneWeights.y;
	if(boneWeights.z > 0.0)
		boneEffect += MatrixPalette[int(boneIndices.z)] * boneWeights.z;
	if(boneWeights.w > 0.0)
		boneEffect += MatrixPalette[int(boneIndices.w)] * boneWeights.w;

	normal = boneEffect * normal;
	vertNormal = normal.xyz;
	vertColour = vec3(1.0);

	vec4 positionScaled = boneEffect * position;
	if(uv.x > 1.5)
	{
		// The game gives its body shaders no clock. The Mimic never holds still, so where its bones are does instead.
		vec3 bones = vec3(0.0);
		for(int i = 0; i < 40; i += 3)
			bones += MatrixPalette[i][3].xyz;
		float clock = dot(bones, vec3(9.0, 7.0, 8.0));
		theVoid = vec3(2.0, 0.0, clock);
		if(uv.x > 3.5)
			positionScaled = vec4((boneEffect * vec4(0.00000, 0.68202, 0.01605, 1.0)).xyz * vec3(1.0, 0.0, 1.0) + position.xyz, 1.0);
		else
		{
		float rise = uv.x - 2.0;
		float own = uv.y * 6.2832;
		float wave = 0.62 + 0.38 * sin(clock * (0.6 + 0.8 * uv.y) + own * 5.0);
		positionScaled.y += rise * wave;
		positionScaled.x += rise * 0.22 * sin(clock * 0.7 + own * 3.0);
		positionScaled.z += rise * 0.22 * sin(clock * 0.9 + own * 7.0);
		theVoid = vec3(1.0, clamp(rise / 0.05, 0.0, 1.0), clock);
		}
	}
	positionScaled.xyz *= FinalScale;
	vec4 o = ModelViewProjection * positionScaled;

	vec4 origin = ModelViewProjection * vec4(0, 0, 0, 1);
	o.z += (origin.z - o.z) * HighResDepthMultiplier;

	// a little further away than it is, so it never covers the body
	if(uv.x > 1.5 && uv.x < 3.5)
		o.z += 0.12 * length(vec3(ModelViewProjection[0][2], ModelViewProjection[1][2], ModelViewProjection[2][2]));

	float clip = ((o.z+1.0) / 2.0);
	clip += targetDepth - 0.5;
	o.z = (clip*2)-1;

	gl_Position = o;
}
