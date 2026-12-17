extends RefCounted

static func motes(parent: Node,span: Vector2,leaves: bool = false) -> CPUParticles2D:
	var dust: CPUParticles2D = CPUParticles2D.new()
	dust.amount = 16 if leaves else 84
	dust.lifetime = 9.0
	dust.preprocess = 8.0
	dust.position = Vector2(span.x*0.5,-15 if leaves else span.y*0.95)
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(span.x*0.62,24 if leaves else span.y*0.3)
	dust.direction = Vector2(-0.45,1) if leaves else Vector2(0.24,-1)
	dust.spread = 28
	dust.gravity = Vector2(0,9 if leaves else -3)
	dust.initial_velocity_min = 66 if leaves else 35
	dust.initial_velocity_max = 108 if leaves else 96
	dust.scale_amount_min = 4 if leaves else 1.4
	dust.scale_amount_max = 8 if leaves else 4.2
	dust.angular_velocity_min = -125
	dust.angular_velocity_max = 125
	dust.color = Color("e59a43") if leaves else Color("ffcf6a")
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color.TRANSPARENT,Color.WHITE,Color.WHITE,Color.TRANSPARENT])
	fade.offsets = PackedFloat32Array([0,0.22,0.67,1])
	dust.color_ramp = fade
	var shader: Shader = Shader.new()
	shader.code = """shader_type canvas_item;
		void fragment() {
			vec2 p = (UV-0.5)*vec2(2.0,3.8);
			COLOR.a *= 0.85*(1.0-smoothstep(0.52,1.0,length(p)));
		}""" if leaves else """shader_type canvas_item;
		render_mode blend_add;
		void fragment() { COLOR.a *= 1.0-smoothstep(0.0,0.5,length(UV-0.5)); }"""
	var effect: ShaderMaterial = ShaderMaterial.new()
	effect.shader = shader
	dust.material = effect
	parent.add_child(dust)
	return dust
