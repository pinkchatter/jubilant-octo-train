class_name Atmosphere
extends RefCounted
## Sky, fog and sun presets shared by the levels.

const FOG := Color(0.5, 0.38, 0.38)


## Foggy dusk: warm low sun, cold sky, haze that hides the level edges.
static func dusk(parent: Node3D) -> WorldEnvironment:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.1, 0.11, 0.22)
	sky_material.sky_horizon_color = Color(0.86, 0.47, 0.27)
	# Below the horizon the sky takes the colour of the fog, so ground that
	# fades into the distance has no visible edge.
	sky_material.ground_horizon_color = FOG
	sky_material.ground_bottom_color = FOG
	sky_material.sun_angle_max = 25.0

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.5, 0.48, 0.62)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = FOG
	environment.fog_density = 0.011
	environment.fog_sky_affect = 0.35
	environment.glow_enabled = true
	environment.glow_intensity = 0.6

	var world := WorldEnvironment.new()
	world.environment = environment
	parent.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-16.0, -128.0, 0.0)
	sun.light_color = Color(1.0, 0.72, 0.5)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	parent.add_child(sun)
	return world
