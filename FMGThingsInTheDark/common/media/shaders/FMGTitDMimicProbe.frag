#version 110
// FMG Things in the Dark: the Mimic (from the game's basicEffect.frag). Its skin is lit like everything else; what is nearly white on
// it (eyes, teeth) shines by itself, and the void round it is black in any light.

varying vec3 theVoid;
varying float floorDepth;

float speck(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 437.58); }
float cloud(vec2 p)
{
	vec2 i = floor(p), f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(speck(i), speck(i + vec2(1.0, 0.0)), f.x), mix(speck(i + vec2(0.0, 1.0)), speck(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Black fire (owner, 2027-01-02: like the tall flames beside it): whirls rise through a flame on its left and right and roll it up. Looked at backwards: where was
// this point before they turned it? p: -1 to 1 across, 0 to 1 up. turn: 0 to 1 and round again. The same sums are in the Viewpoint add-on (ThingsintheDark-Addon, mimic.glsl).
float fire(vec2 p, float own, float turn)
{
	vec2 q = vec2(p.x * 0.34, p.y);
	for(int i = 0; i < 4; i++)
	{
		float n = float(i), s = fract(turn + n * 0.25 + own * 0.618), side = mod(n + floor(own), 2.0) < 0.5 ? 1.0 : -1.0;
		vec2 d = q - vec2(side * (0.15 + 0.05 * sin(own * 5.0 + n * 2.0)), 1.25 * s - 0.05);
		float a = side * 1.1 * sin(3.14159 * s) * exp(-dot(d, d) / 0.03);
		q += vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a)) - d;
	}
	q.x += 0.05 * q.y * sin(6.2832 * (turn + own * 0.37) - 5.0 * q.y);
	float thin = abs(q.x) / (0.30 * max(1.0 - 0.8 * q.y, 0.08));
	float a = (1.0 - smoothstep(0.0, 1.0, thin)) * smoothstep(-0.04, 0.3, q.y) * (1.0 - smoothstep(0.3, 1.0, q.y));
	return a * (1.0 - smoothstep(0.55, 1.0, abs(p.x))) * smoothstep(0.0, 0.25, p.y) * (1.0 - smoothstep(0.85, 1.0, p.y));
}

// The blaze behind it. Nine wide flames out of one point, round a dark middle (owner, 2027-01-02). p: tiles from that point. The same sums are in mimic.glsl.
float blaze(vec2 p, float own, float turn)
{
	float left = 1.0 - 0.85 * (1.0 - smoothstep(0.15, 0.68, length(vec2(p.x, p.y > 0.0 ? p.y * 0.8 : p.y))));
	for(int j = 0; j < 9; j++)
	{
		float m = float(j), h = (m + 0.5) * 0.69813 + 0.35 * sin(m * 2.4 + own) + 0.16 * sin(6.2832 * (turn + m * 0.37)), up = cos(h), out_ = sin(h);
		float far = (1.05 + 0.45 * max(up, 0.0) - 0.1 * max(-up, 0.0)) * (0.88 + 0.14 * sin(m * 4.1 + own * 1.3) + 0.1 * sin(6.2832 * (turn + m * 0.618)));
		vec2 e = vec2((p.x * up - p.y * out_) / 1.5, p.x * out_ + p.y * up) / far, q = e;
		if(e.y < 0.0 || e.y > 1.0 || abs(e.x) > 0.6)
			continue;
		float mine = m * 3.7 + 2.0 + own * 0.1;
		for(int i = 0; i < 4; i++)
		{
			float n = float(i), s = fract(turn + n * 0.25 + mine * 0.618), side = mod(n + m, 2.0) < 0.5 ? 1.0 : -1.0;
			vec2 d = q - vec2(side * (0.15 + 0.05 * sin(mine * 5.0 + n * 2.0)), 1.25 * s - 0.05);
			float a = side * 1.1 * sin(3.14159 * s) * exp(-dot(d, d) / 0.03);
			q += vec2(d.x * cos(a) - d.y * sin(a), d.x * sin(a) + d.y * cos(a)) - d;
		}
		q.x += 0.05 * q.y * sin(6.2832 * (turn + mine * 0.37) - 5.0 * q.y);
		float thin = abs(q.x) / (0.34 * max(1.0 - 0.8 * q.y, 0.08));
		left *= 1.0 - 0.9 * (1.0 - smoothstep(0.1, 1.0, thin)) * smoothstep(-0.04, 0.14, q.y) * (1.0 - smoothstep(0.45, 1.0, q.y)) * (1.0 - smoothstep(0.85, 1.0, e.y)) * (1.0 - smoothstep(0.42, 0.6, abs(e.x)));
	}
	return 1.0 - left;
}

// The game draws faded walls and everything see-through after the bodies, and whatever stands behind a dot drawn here is then missing, however clear the dot is (owner,
// 2027-01-02: behind the smoke one should just see the background). So the clearer a place, the more of its dots count as lying just before the floor one sees
// there: on the floor that changes nothing, and a faded wall before that floor is drawn over them. a: how dark, 0 to 1.
void behind(float a)
{
	float place = 0.0078125;
	vec2 spot = floor(gl_FragCoord.xy);
	for(float part = 0.25; part > 0.01; part *= 0.25)          // neighbours as different as can be, so that it looks smooth
	{
		vec2 odd = mod(spot, 2.0);
		place += part * (odd.x < 0.5 ? 3.0 * odd.y : 2.0 - odd.y);
		spot = floor(spot * 0.5);
	}
	if(place >= sqrt(a / 0.5))
		gl_FragDepth = max(gl_FragCoord.z, floorDepth);
}

varying vec3 vertColour; 
varying vec3 vertNormal;
varying vec2 texCoords;

uniform sampler2D Texture;
uniform float Alpha;
uniform float LightingAmount;

uniform vec3 TintColour;

uniform vec3 AmbientColour;
uniform vec3 Light0Direction;
uniform vec3 Light0Colour;
uniform vec3 Light1Direction;
uniform vec3 Light1Colour;
uniform vec3 Light2Direction;
uniform vec3 Light2Colour;
uniform vec3 Light3Direction;
uniform vec3 Light3Colour;
uniform vec3 Light4Direction;
uniform vec3 Light4Colour;
uniform float HueChange;

#include "util/math"
#include "util/hueShift"

void main()
{
	gl_FragDepth = gl_FragCoord.z;
	if(theVoid.x > 2.5)
	{
		float a = texture2D(Texture, vec2(0.30664063, 0.02343750)).r > 0.5 ? 0.93 * blaze(texCoords, theVoid.y, theVoid.z) : 0.0;
		if(a < 0.008)
			discard;
		behind(a);
		gl_FragColor = vec4(0.0, 0.0, 0.0, Alpha * a);
		return;
	}
	if(theVoid.x > 1.5)
	{
		// the pool: tongues that creep outwards, torn at the edge; there is less of it, and smaller, while it climbs
		if(theVoid.y < 0.02)
			discard;
		vec2 p = ((texCoords - vec2(4.0, 0.0) - vec2(0.01953125, 0.00390625)) / 0.08593750 * 2.0 - 1.0) / mix(0.35, 1.0, theVoid.y);
		float r = length(p);
		float t = theVoid.z * 0.12;
		vec2 way = p / max(r, 0.001);
		float tongue = cloud(way * 2.6 + vec2(t, -t)) * 0.65 + cloud(way * 5.5 + vec2(r * 2.0 - t * 2.0, t)) * 0.35;
		float a = theVoid.y * 0.93 * (1.0 - smoothstep(0.22 + 0.36 * tongue, 0.52 + 0.46 * tongue, r)) * (1.0 - smoothstep(0.85, 1.0, r));
		if(a < 0.03)
			discard;
		gl_FragColor = vec4(0.0, 0.0, 0.0, Alpha * a);
		return;
	}
	if(theVoid.x > 0.5)
	{
		// a flame: full at the foot, narrower and thinner towards the tip, nowhere an edge
		float a = 0.62 * fire(texCoords, theVoid.y, theVoid.z);
		if(a < 0.008)
			discard;
		behind(a);
		gl_FragColor = vec4(0.0, 0.0, 0.0, Alpha * a);
		return;
	}

	vec3 normal = normalize(vertNormal);

	vec4 texSample = texture2D(Texture, texCoords);

	if(texSample.w < 0.01)
	{
	    discard;
	}

	vec3 col = texSample.xyz;

    float dotprod;
    if(HueChange != 0.0)
    {
        col = hueShift(col, HueChange);
    }

	const float QuantiseLevels = 8.0;
	vec3 lighting = vec3(0.0);

	dotprod = max(dot(normal, normalize(Light0Direction)), 0.0);
	
	lighting += Light0Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light1Direction)), 0.0);
	
	lighting += Light1Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light2Direction)), 0.0);
	
	lighting += Light2Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light3Direction)), 0.0);
	
	lighting += Light3Colour * dotprod;

	dotprod = max(dot(normal, normalize(Light4Direction)), 0.0);
	
	lighting += Light4Colour * dotprod;

	lighting += AmbientColour;
	lighting.x = min(lighting.x, 1.0);
	lighting.y = min(lighting.y, 1.0);
	lighting.z = min(lighting.z, 1.0);

	float shine = smoothstep(0.3, 0.6, min(texSample.x, min(texSample.y, texSample.z)));
	lighting = mix(lighting, vec3(1.0), shine);

	vec3 tintColour = TintColour;
	col = vec3(col.x * tintColour.x * lighting.x, col.y * tintColour.y * lighting.y, col.z * tintColour.z * lighting.z);

    vec4 fragCol = vec4(Alpha * col * vertColour, Alpha * texSample.w);
	gl_FragColor = fragCol;
}
