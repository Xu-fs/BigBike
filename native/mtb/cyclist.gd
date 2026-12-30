extends "res://mtb/parts.gd"
## Rigid local meshes, driven by the contact solver in rider.gd. Limb +Y
## points towards the body, -Z faces the kneecap, +Z faces the elbow pad.
const NAVY := Color("1c2a3b")
const RED := Color("c42b16")
const CLOTH := Color("29394d")
const ANKLE := Vector3(0,0.087,0.052)
const SHOULDER := Vector3(0.194,0.499,0)
const WRIST := Vector3(0,0.033,0.051)
var torso: Node3D
var head: Node3D
var hips: Node3D
var hands: Array[Node3D] = []
var shoes: Array[Node3D] = []
var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var sleeves: Array[Node3D] = []
var forearms: Array[Node3D] = []

func build(root: Node3D) -> void:
	_jacket(root)
	_helmet(root)
	oval(Vector3(0,0,0.011),Vector3(0.341,0.219,0.26),NAVY)
	oval(Vector3(0,0.043,0),Vector3(0.345,0.137,0.241),BLACK)
	hips = part(root,"Shorts")
	for i in 2:
		_arm(root,i)
		_leg(root,i)

func _jacket(root: Node3D) -> void:
	loft([Vector4(-0.028,0.135,0.11,0), Vector4(0.07,0.17,0.129,0),
		Vector4(0.16,0.143,0.105,0.008), Vector4(0.255,0.155,0.107,0.007),
		Vector4(0.38,0.197,0.137,-0.006), Vector4(0.46,0.214,0.127,0),
		Vector4(0.512,0.198,0.104,0), Vector4(0.56,0.082,0.08,0)],PAINT)
	tube(Y*0.518,Y*0.673,0.079,BLACK,RUBBER,0.068)
	tube(Y*0.55,Y*0.571,0.088,RED)
	# Shoulder webbing, chest buckle and hydration tube.
	for s in [-1,1]:
		var upper := Vector3(s*0.129,0.513,0.123)
		var front := Vector3(s*0.111,0.423,-0.116)
		var waist := Vector3(s*0.13,0.17,0.049)
		cable(upper,upper+Y*0.072,front+Y*0.19,front,0.024,NAVY)
		cable(front,front-Y*0.148,waist-Z*0.171,waist,0.019,NAVY)
		tube(waist,Vector3(s*0.087,0.159,0.16),0.022,BLACK)
		box(Vector3(0.113*s,0.408,-0.132),Vector3(0.04,0.047,0.014),SLATE,METAL)
	tube(Vector3(-0.11,0.36,-0.133),Vector3(0.11,0.36,-0.133),0.012,NAVY)
	box(Vector3(0,0.36,-0.148),Vector3(0.043,0.029,0.014),SLATE)
	cable(Vector3(0.123,0.51,0.15),Vector3(0.22,0.71,0),Vector3(0.12,0.46,-0.217),
		Vector3(0.053,0.33,-0.14),0.007,TEAM[0])
	loft([Vector4(0.112,0.026,0.018,0.132),Vector4(0.134,0.104,0.061,0.148),
		Vector4(0.21,0.139,0.087,0.154),Vector4(0.413,0.145,0.09,0.153),
		Vector4(0.507,0.116,0.063,0.142),Vector4(0.535,0.028,0.022,0.132)],NAVY)
	oval(Vector3(0,0.326,0.216),Vector3(0.221,0.331,0.081),SLATE)
	oval(Vector3(0,0.275,0.243),Vector3(0.157,0.197,0.054),BLACK)
	for s in [-1,1]:
		tube(Vector3(s*0.076,0.425,0.236),Vector3(0,0.377,0.257),0.011,ICE)
		tube(Vector3(s*0.083,0.336,0.249),Vector3(s*0.065,0.193,0.228),0.006,PAINT)
		tube(Vector3(s*0.13,0.237,0.188),Vector3(s*0.099,0.435,0.201),0.01,BLACK)
	box(Vector3(0,0.237,0.269),Vector3(0.075,0.015,0.009),FIRE)
	torso = part(root,"JerseyPack")

func _helmet(root: Node3D) -> void:
	loft([Vector4(-0.138,0.066,0.09,0.012),Vector4(-0.114,0.124,0.128,0.012),
		Vector4(-0.054,0.148,0.152,0.006),Vector4(0.046,0.15,0.166,0),
		Vector4(0.123,0.116,0.139,0),Vector4(0.152,0.035,0.06,0)],BLACK,RUBBER)
	loft([Vector4(0.031,0.153,0.174,0.001),Vector4(0.077,0.155,0.185,0.005),
		Vector4(0.133,0.131,0.156,0.009),Vector4(0.164,0.079,0.108,0.015),
		Vector4(0.176,0.001,0.001,0.012)],PAINT)
	# Wrap-around lens, elastic band, vented jaw shell and brow peak.
	loft([Vector4(-0.026,0.153,0.17,0.002),Vector4(0.014,0.155,0.173,0.002)],ICE)
	oval(Vector3(0,0.001,-0.113),Vector3(0.314,0.139,0.148),BLACK,RUBBER)
	oval(Vector3(0,0.002,-0.124),Vector3(0.294,0.103,0.145),Color("0abbda"),VISOR)
	oval(Vector3(0,0.025,-0.189),Vector3(0.154,0.012,0.014),Color("85eff5"),VISOR)
	var peak := Basis(X,0.153)
	oval(Vector3(0,0.084,-0.15),Vector3(0.334,0.031,0.233),PAINT,SATIN,peak)
	oval(Vector3(0,0.077,-0.16),Vector3(0.316,0.023,0.22),BLACK,SATIN,peak)
	loft([Vector4(-0.148,0.09,0.127,-0.059),Vector4(-0.126,0.129,0.161,-0.054),
		Vector4(-0.085,0.148,0.172,-0.045),Vector4(-0.061,0.143,0.158,-0.047)],PAINT)
	loft([Vector4(-0.151,0.085,0.128,-0.061),Vector4(-0.133,0.119,0.151,-0.059)],NAVY)
	for slot in range(-2,3):
		oval(Vector3(slot*0.021,-0.099,-0.216+0.0026*slot*slot),Vector3(0.013,0.041,0.014),NAVY)
	for s in [-1,1]:
		var ear: Vector3 = X*0.125*s
		oval(ear-Y*0.056,Vector3(0.065,0.112,0.185),PAINT)
		oval(ear+X*0.031*s-Y*0.051,Vector3(0.011,0.05,0.073),NAVY)
		oval(ear+X*0.033*s,Vector3(0.011,0.041,0.102),BLACK)
		tube(ear+X*0.038*s-Y*0.006-Z*0.025,ear+X*0.038*s-Y*0.006+Z*0.025,0.006,FIRE)
		tube(ear+Y*0.068,ear+Y*0.068+X*s*0.037,0.019,BLACK,METAL)
		oval(Vector3(s*0.068,0.158,0.011),Vector3(0.039,0.026,0.164),BLACK)
		oval(Vector3(s*0.075,0.092,0.144),Vector3(0.058,0.037,0.044),NAVY)
		oval(Vector3(s*0.114,-0.091,-0.14),Vector3(0.019,0.036,0.068),NAVY,SATIN,Basis(Y,s*0.63))
	head = part(root,"FullFace")

func _arm(root: Node3D, i: int) -> void:
	loft([Vector4(-0.024,0.05,0.049,0),Vector4(0.092,0.064,0.064,0),
		Vector4(0.208,0.079,0.083,0),Vector4(0.295,0.084,0.079,0),
		Vector4(0.352,0.056,0.061,0),Vector4(0.377,0.001,0.001,0)],PAINT)
	tube(Y*0.141,Y*0.185,0.077,RED,SATIN,0.08,16)
	tube(Y*0.124,Y*0.14,0.074,ICE,SATIN,0.078,16)
	sleeves.append(part(root,"Sleeve%d"%i))
	tube(Vector3.ZERO,Y*0.233,0.037,CLOTH,SATIN,0.06,16)
	tube(Y*0.19,Y*0.295,0.068,BLACK,RUBBER,0.063,16)
	oval(Y*0.273+Z*0.027,Vector3(0.133,0.174,0.112),SLATE)
	oval(Y*0.279+Z*0.061,Vector3(0.102,0.122,0.068),NAVY)
	tube(Y*0.012,Y*0.051,0.044,TEAM[i])
	forearms.append(part(root,"ElbowGuard%d"%i))
	oval(WRIST*0.66,Vector3(0.106,0.089,0.117),BLACK,RUBBER)
	oval(Vector3(0,0.043,0.019),Vector3(0.094,0.036,0.082),TEAM[i])
	for j in 4:
		oval(Vector3(0.022*(j-1.5),0,-0.025),Vector3(0.022,0.073,0.042),NAVY)
	oval(Vector3((1-i*2)*0.046,-0.017,0.016),Vector3(0.032,0.044,0.07),BLACK)
	hands.append(part(root,"Glove%d"%i))

func _leg(root: Node3D, i: int) -> void:
	loft([Vector4(-0.016,0.067,0.064,0),Vector4(0.087,0.072,0.078,-0.004),
		Vector4(0.221,0.087,0.103,-0.011),Vector4(0.348,0.092,0.114,0),
		Vector4(0.449,0.083,0.09,0),Vector4(0.494,0.035,0.04,0)],NAVY)
	tube(Y*0.108,Y*0.147,0.09,CLOTH,SATIN,0.094,16)
	oval(Vector3((2*i-1)*0.081,0.282,0),Vector3(0.036,0.221,0.149),SLATE)
	thighs.append(part(root,"Thigh%d"%i))
	loft([Vector4(0,0.042,0.046,0),Vector4(0.127,0.048,0.056,0.009),
		Vector4(0.243,0.065,0.079,0.012),Vector4(0.315,0.064,0.067,0.006),
		Vector4(0.426,0.063,0.067,0)],CLOTH)
	tube(Y*0.08,Y*0.119,0.056,TEAM[i])
	tube(Y*0.299,Y*0.417,0.073,BLACK,RUBBER)
	oval(Y*0.42,Vector3(0.155,0.167,0.161),BLACK)
	oval(Y*0.395-Z*0.049,Vector3(0.151,0.213,0.122),SLATE)
	oval(Y*0.405-Z*0.082,Vector3(0.135,0.146,0.074),NAVY)
	box(Vector3(0,0.397,-0.118),Vector3(0.067,0.015,0.009),TEAM[i])
	shins.append(part(root,"KneeGuard%d"%i))
	loft([Vector4(0,0.057,0.129,0.021),Vector4(0.024,0.062,0.138,0.02),
		Vector4(0.031,0.062,0.137,0.019)],BLACK,RUBBER)
	loft([Vector4(0.029,0.063,0.136,0.019),Vector4(0.066,0.062,0.128,0.022),
		Vector4(0.103,0.055,0.079,0.056),Vector4(0.123,0.043,0.057,0.064)],TEAM[i])
	oval(Vector3(0,0.055,-0.073),Vector3(0.109,0.056,0.096),NAVY)
	for s in [-1,1]:
		tube(Vector3(s*0.053,0.052,-0.028),Vector3(s*0.053,0.084,0.047),0.008,NAVY)
		tube(Vector3(s*0.054,0.048,0.01),Vector3(s*0.054,0.074,0.067),0.007,ICE)
	for j in 3:
		tube(Vector3(-0.045,0.084+0.01*j,-0.031+0.023*j),
			Vector3(0.045,0.084+0.01*j,-0.031+0.023*j),0.009,BLACK)
	shoes.append(part(root,"Shoe%d"%i))
