#version 110
// FMG Things in the Dark: the Mimic (from the game's basicEffect.frag). Its skin is lit like everything else; what is nearly white on
// it (eyes, teeth) shines by itself, and the void round it is black in any light.

varying vec3 theVoid;

float speck(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 437.58); }
float cloud(vec2 p)
{
	vec2 i = floor(p), f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(speck(i), speck(i + vec2(1.0, 0.0)), f.x), mix(speck(i + vec2(0.0, 1.0)), speck(i + vec2(1.0, 1.0)), f.x), f.y);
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
		vec2 p = texCoords;
		float t = theVoid.z * 0.25;
		p.x += (cloud(vec2(p.y * 2.2 - t, theVoid.y)) - 0.5) * 1.1 * p.y;
		float d = abs(p.x) / (1.0 - 0.55 * p.y);
		float a = 0.62 * (1.0 - smoothstep(0.0, 1.0, d)) * smoothstep(0.0, 0.35, p.y) * (1.0 - smoothstep(0.35, 1.0, p.y));
		a *= 0.6 + 0.6 * cloud(vec2(p.x * 1.6 + theVoid.y, p.y * 2.4 - t));
		if(a < 0.008)
			discard;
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
