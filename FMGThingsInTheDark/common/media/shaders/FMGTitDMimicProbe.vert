#version 330
// FMG Things in the Dark: the Mimic's body (from the game's basicEffect.vert) and the void round it. Written into the mod by
// tools/make-mimic-probe-body.js. A point with u from 6 belongs to a flame on its body (make-mimic-probe-body.js says how), one with u 4 to 5
// to the pool on the ground, which stays flat under its hips whatever the body does. It hangs on two bones, the hips and one of a skirt it never wears:
// the climbs turn that one, a quarter turn = no pool (owner, 2026-12-29).

layout (location = 0) in vec4 vertex;
layout (location = 1) in vec4 normal;
layout (location = 2) in vec4 boneWeights;
layout (location = 3) in vec4 boneIndices;
layout (location = 4) in vec2 uv;

out vec3 vertColour;
out vec3 vertNormal;
out vec2 texCoords;
out float floorDepth;                 // how far away the floor is that one sees behind this point
out vec3 theVoid;                     // is it the void (0 no, 1 a flame, 2 the pool), a flame's own number or how much of the pool there is, a clock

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
	floorDepth = 0.0;

	mat4 boneEffect = mat4(0.0);
	float least = uv.x > 5.5 ? 0.05 : 0.0;          // a flame's bone with hardly any weight is only its clock
	if(boneWeights.x > least)
		boneEffect += MatrixPalette[int(boneIndices.x)] * boneWeights.x;
	if(boneWeights.y > least)
		boneEffect += MatrixPalette[int(boneIndices.y)] * boneWeights.y;
	if(boneWeights.z > least)
		boneEffect += MatrixPalette[int(boneIndices.z)] * boneWeights.z;
	if(boneWeights.w > least)
		boneEffect += MatrixPalette[int(boneIndices.w)] * boneWeights.w;

	if(least > 0.0)
		boneEffect /= boneEffect[3][3];

	normal = boneEffect * normal;
	vertNormal = normal.xyz;
	vertColour = vec3(1.0);

	if(uv.x > 1.5 && uv.x < 3.5)
	{
		// the flames Project Viewpoint draws: here the shader has its own
		gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
		return;
	}
	vec4 positionScaled = boneEffect * position;
	if(uv.x > 1.5)
	{
		// The game gives its body shaders no clock. The Mimic never holds still, so where its bones are does instead.
		vec3 bones = vec3(0.0);
		for(int i = 0; i < 40; i += 3)
			bones += MatrixPalette[i][3].xyz;
		float clock = dot(bones, vec3(9.0, 7.0, 8.0));
		theVoid = vec3(2.0, 0.0, clock);
		if(uv.x < 5.5)
		{
			// Nearly all of its weight is on the bone on the ground, for Project Viewpoint, which draws it with its own shader and only by the bones
			// (owner, 2027-01-01). What counts here are the two others, 1% each: the hips and the skirt.
			mat4 a = mat4(0.0), b = mat4(0.0);
			int found = 0;
			for(int i = 0; i < 4; i++)
				if(boneWeights[i] > 0.0 && boneWeights[i] < 0.5)
				{
					if(found == 0)
						a = MatrixPalette[int(boneIndices[i])];
					else
						b = MatrixPalette[int(boneIndices[i])];
					found++;
				}
			theVoid.y = found == 2 ? clamp(dot(normalize(a[0].xyz), normalize(b[0].xyz)), 0.0, 1.0) : 1.0;
			vec3 hips = found == 2 ? ((a + b) * vec4(0.00000, 0.68202, 0.01605, 1.0)).xyz * 0.5 : vec3(0.0);
			positionScaled = vec4(hips.x + position.x, 0.004, hips.z + position.z, 1.0);
		}
		else
		{
			// a flame: its foot is a point of the body, its picture always faces the camera
			float size = floor((uv.x - 6.0) * 0.5), across = uv.x - 6.0 - 2.0 * size - 0.5;
			float own = floor(uv.y), up = fract(uv.y) * 2.0;
			float wave = (0.55 + 0.45 * fract(own * 0.618)) * (0.85 + 0.15 * sin(clock * (0.6 + fract(own * 0.37)) + own * 5.0));
			vec2 wide = size > 2.5 ? vec2(0.42, 0.56) : size > 1.5 ? vec2(0.46, 0.68) : size > 0.5 ? vec2(0.41, 0.45) : vec2(0.32, 0.46);
			vec3 side = normalize(vec3(ModelViewProjection[0][0], ModelViewProjection[1][0], ModelViewProjection[2][0]));
			float foot = size > 1.5 ? 0.16 : 0.36;               // so much of it is below its point
			bool blaze = size > 3.5;          // the large one behind it all: from 1.15 tiles below the middle of the body to 1.7 above, 1.45 to each side
			texCoords = blaze ? vec2(across * 2.9, up * 2.85 - 1.15) : vec2(across * 2.0, up);
			positionScaled.xyz += blaze ? side * texCoords.x / 1.5 : side * wide.x * across;
			positionScaled.y += blaze ? texCoords.y / 1.5 : wide.y * (up * wave - foot);
			// its clock: how far that bone has turned about the hips' left-right line, 0 to 1 and round again (tools/mimic_rig.js, clockBone)
			float turned = 0.0;
			for(int i = 0; i < 4; i++)
				if(boneWeights[i] > 0.0 && boneWeights[i] < 0.05)
				{
					mat4 c = MatrixPalette[int(boneIndices[i])];
					vec3 line = normalize(c[0].xyz), a = normalize(cross(line, vec3(0.3, 0.5, 0.8))), b = cross(line, a);
					turned = atan(dot(c[1].xyz, b), dot(c[1].xyz, a)) / 6.2831853;
				}
			theVoid = blaze ? vec3(3.0, 20.0 + 0.6 * sin(clock * 0.11), turned) : vec3(1.0, own + 0.05 * sin(clock * 0.3), turned);
		}
	}
	positionScaled.xyz *= FinalScale;
	vec4 o = ModelViewProjection * positionScaled;

	vec4 origin = ModelViewProjection * vec4(0, 0, 0, 1);
	o.z += (origin.z - o.z) * HighResDepthMultiplier;

	float before = 0.0;
	// all flames stand behind the body, each a hair nearer than the one drawn before it, so none cuts a hard edge into another
	if(uv.x > 5.5)
	{
		// one upright sheet through the middle of the body: how far away it is depends only on where on the screen a point lands
		o.z = origin.z + (o.y - origin.y) / ModelViewProjection[1][1] * ModelViewProjection[1][2];
		o.z += (origin.z - o.z) * HighResDepthMultiplier;
		float tile = length(vec3(ModelViewProjection[0][2], ModelViewProjection[1][2], ModelViewProjection[2][2]));
		before = (0.06 + 0.00003 * float(gl_VertexID % 4096)) * tile;
		o.z += (uv.x > 13.5 ? 0.34 : 0.3) * tile - before + 0.06 * tile;
		// straight on from the eye through this point, down to the floor
		vec3 x = vec3(ModelViewProjection[0][0], ModelViewProjection[1][0], ModelViewProjection[2][0]), y = vec3(ModelViewProjection[0][1], ModelViewProjection[1][1], ModelViewProjection[2][1]);
		vec3 on = cross(x, y);
		vec4 down = ModelViewProjection * vec4(positionScaled.xyz - on * (positionScaled.y / (abs(on.y) < 0.0001 ? 0.0001 : on.y)), 1.0);
		floorDepth = down.z + (origin.z - down.z) * HighResDepthMultiplier - before;
	}

	float clip = ((o.z+1.0) / 2.0);
	clip += targetDepth - 0.5;
	o.z = (clip*2)-1;
	floorDepth = (floorDepth + 1.0) / 2.0 + targetDepth - 0.5;

	gl_Position = o;
}
