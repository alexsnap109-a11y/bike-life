-- Bike Life by ekiy : roues arriere et figures a moto ou en quad.
-- X : leve ou repose la roue avant.  Y : figure suivante.  C : swerve (coup de guidon a gauche puis a droite, maintenir pour enchainer).
-- Frein + F (manette : frein + triangle, ou Y) : la moto pile et le pilote passe par-dessus le guidon en salto.
-- Frein + C (manette : frein + fleche droite) : la moto se leve sur la roue avant et fait un tour complet. Direction a gauche : tour a gauche.
-- Manette : fleche droite leve la roue, puis change de figure. Fleche droite maintenue : repose la roue. Fleche gauche : swerve.

local VERSION = "0.7.4"
local MOD = "Bike Life by ekiy"

local KEY_UP = "X"
local KEY_TRICK = "Y"
local KEY_SWERVE = "C"
local PAD_SWERVE = "DPAD_LEFT"
local KEY_FLIP = "F" -- avec le frein : salto par-dessus le guidon
local PAD_FLIP = "TRIANGLE" -- avec le frein (Y sur une manette Xbox)
local ANGLE = 58 -- hauteur de la roue arriere, en degres
local MIN_SPEED = 2.5 -- m/s : il faut rouler un peu
local LIFT = 2.2 -- vitesse a laquelle la roue monte (rad/s)
local DROP = 1.3 -- vitesse a laquelle elle redescend
local CROUCH = true -- "auto" = Lucia et Jason restent assis, seuls leurs bras bougent (vetements et cheveux restent en place), les autres bougent tout le corps ; false = tout le corps pour tous, true = tous assis
local GEAR_DROP = false -- true = retrograder repose la roue avant
local CLOTHES = false -- true (avec CROUCH = false) = Lucia enleve sa veste et met une casquette pendant les figures, puis se rhabille
local CAP = "0x44E21C90C62B1D1B" -- la casquette
local BODY = false -- true = Lucia met une combinaison de sport noire quand elle roule, puis remet ses vetements a pied ; false = elle garde sa tenue
local STEER = 1.7 -- virage pendant la roue arriere a basse vitesse (rad/s)
local STEER_FAST = 1.1 -- le meme virage a haute vitesse
local GRIP = 18 -- entre les deux : force du virage (m/s2)
local SWERVE = 2.2 -- force du swerve (rad/s)
local SWERVE_TIME = 0.75 -- duree d'un ecart, en secondes

local clock = 0.0
local function log(m)
	vise.log("bike life: " .. m)
end

local refused = {}
local function call(name, sig, ...)
	local r = table.pack(pcall(vise.native.call, name, sig, ...))
	if not r[1] and not refused[name] then
		refused[name] = true
		log(name .. " refused: " .. tostring(r[2]))
	end
	return table.unpack(r, 1, r.n)
end

local function ask(kind, name, sig, ...)
	local ok, a, b, c = call(name, sig, ...)
	if ok and type(a) == kind then
		return a, b, c
	end
	return nil
end

local function valid(h)
	return type(h) == "string" and vise.native.handle_valid(h)
end

-- Axes of an entity in the world: right, forward, up.
local function axes(e)
	local ox, oy, oz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", e, 0.0, 0.0, 0.0)
	if ox == nil then
		return nil
	end
	local out = {}
	for i, a in { { 1.0, 0.0, 0.0 }, { 0.0, 1.0, 0.0 }, { 0.0, 0.0, 1.0 } } do
		local x, y, z = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", e, a[1], a[2], a[3])
		if x == nil then
			return nil
		end
		out[i] = { x - ox, y - oy, z - oz }
	end
	return out[1], out[2], out[3]
end

local kinds, quads = {}, {}
local function rideable(v)
	local model = ask("string", "ENTITY::GET_ENTITY_MODEL", "h->u64", v)
	if model == nil then
		return false
	end
	if kinds[model] == nil then
		quads[model] = ask("boolean", "VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "u64->b", model) == true
		kinds[model] = quads[model] or ask("boolean", "VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model) == true
	end
	return kinds[model]
end

local function my_bike(p)
	local v = ask("string", "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", p, false)
	if not valid(v) or not rideable(v) then
		return nil
	end
	if ask("string", "VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1) ~= p then
		return nil
	end
	return v
end


-- Figures : le corps est calcule dans le repere de la moto, os par os.
local function qmul(a, b)
	return {
		a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2],
		a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
		a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4],
		a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3],
	}
end
local function qinv(a)
	return { -a[1], -a[2], -a[3], a[4] }
end
local function qnorm(a)
	local l = math.sqrt(a[1] ^ 2 + a[2] ^ 2 + a[3] ^ 2 + a[4] ^ 2)
	return { a[1] / l, a[2] / l, a[3] / l, a[4] / l }
end
local function qaxis(x, y, z, deg)
	local h = math.rad(deg) / 2
	local s = math.sin(h)
	return { x * s, y * s, z * s, math.cos(h) }
end
local function qturn(q, v)
	local tx = 2 * (q[2] * v[3] - q[3] * v[2])
	local ty = 2 * (q[3] * v[1] - q[1] * v[3])
	local tz = 2 * (q[1] * v[2] - q[2] * v[1])
	return {
		v[1] + q[4] * tx + q[2] * tz - q[3] * ty,
		v[2] + q[4] * ty + q[3] * tx - q[1] * tz,
		v[3] + q[4] * tz + q[1] * ty - q[2] * tx,
	}
end
local function add(a, b, k)
	k = k or 1
	return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k }
end
local function dot(a, b)
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end
local function cross(a, b)
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function len(a)
	return math.sqrt(dot(a, a))
end
local function unit(a)
	local l = math.max(len(a), 1e-6)
	return { a[1] / l, a[2] / l, a[3] / l }
end
local function qbetween(a, b) -- shortest turn from a to b
	a, b = unit(a), unit(b)
	local w = 1 + dot(a, b)
	if w < 1e-4 then
		return { 0, 0, 1, 0 }
	end
	return qnorm({ a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1], w })
end
local function qeuler(x, y, z) -- turn order of the game: X, then Y, then Z (measured)
	return qmul(qmul({ 0, 0, math.sin(z / 2), math.cos(z / 2) }, { 0, math.sin(y / 2), 0, math.cos(y / 2) }), { math.sin(x / 2), 0, 0, math.cos(x / 2) })
end
local function qmatrix(r, f, u)
	local w = math.sqrt(math.max(0, 1 + r[1] + f[2] + u[3])) / 2
	local x = math.sqrt(math.max(0, 1 + r[1] - f[2] - u[3])) / 2
	local y = math.sqrt(math.max(0, 1 - r[1] + f[2] - u[3])) / 2
	local z = math.sqrt(math.max(0, 1 - r[1] - f[2] + u[3])) / 2
	if w > 0.1 then
		x = if f[3] - u[2] < 0 then -x else x
		y = if u[1] - r[3] < 0 then -y else y
		z = if r[2] - f[1] < 0 then -z else z
	else
		local m = math.max(x, y, z)
		if m == x then
			y = if r[2] + f[1] < 0 then -y else y
			z = if u[1] + r[3] < 0 then -z else z
			w = if f[3] - u[2] < 0 then -w else w
		elseif m == y then
			x = if r[2] + f[1] < 0 then -x else x
			z = if f[3] + u[2] < 0 then -z else z
			w = if u[1] - r[3] < 0 then -w else w
		else
			x = if u[1] + r[3] < 0 then -x else x
			y = if f[3] + u[2] < 0 then -y else y
			w = if r[2] - f[1] < 0 then -w else w
		end
	end
	return qnorm({ x, y, z, w })
end

local BONES = {
	root = "SKEL_ROOT", spine0 = "SKEL_Spine0", spine2 = "SKEL_Spine2", neck = "SKEL_Neck1", head = "SKEL_Head",
	rarm = "SKEL_R_UpperArm", rfore = "SKEL_R_Forearm", rhand = "SKEL_R_Hand",
	larm = "SKEL_L_UpperArm", lfore = "SKEL_L_Forearm", lhand = "SKEL_L_Hand",
	rthigh = "SKEL_R_Thigh", rcalf = "SKEL_R_Calf", rfoot = "SKEL_R_Foot",
	lthigh = "SKEL_L_Thigh", lcalf = "SKEL_L_Calf", lfoot = "SKEL_L_Foot",
}

-- seat : place du bassin par rapport au milieu du guidon, dans le repere de la moto (droite, avant, haut), en metres.
-- hips, chest, head : vers ou pointent le haut et la droite de cette partie du corps.
-- bras et jambes : "hold" garde la prise, sinon directions { haut du membre, bas }.
-- Toutes les directions sont dans un repere a plat : droite, avant, haut du monde.
local TRICKS = {
	{ name = "Main au sol", touch = true, angle = 62, seat = { -0.05, -0.7, -0.17 },
		hips = { { 0, -0.95, 0.3 }, { 0.94, 0, 0.3 } }, chest = { { -0.12, -0.96, 0.2 }, { 0.2, 0.15, 0.95 } }, head = { { -0.1, -0.95, 0.2 }, { 0.6, 0, 0.75 } },
		rarm = "hold", larm = { { -0.1, -0.22, -0.97 }, { -0.03, -0.18, -0.98 } }, rleg = "hold", lleg = "hold" },
	{ name = "Sans les mains", angle = 62, seat = { 0, -0.63, -0.12 },
		hips = { { 0, -0.45, 0.9 }, { 1, 0, 0 } }, chest = { { 0, -0.12, 1 }, { 1, 0, 0 } }, head = { { 0, -0.35, 0.94 }, { 1, 0, 0 } },
		rarm = { { 0.76, -0.2, -0.62 }, { 0.84, -0.1, -0.53 } }, larm = { { -0.76, -0.2, -0.62 }, { -0.84, -0.1, -0.53 } }, rleg = "hold", lleg = "hold" },
	{ name = "Debout sur l'arriere", angle = 72, seat = { 0, 0.04, 0.4 },
		hips = { { 0, 0.3, 0.95 }, { 1, 0, 0 } }, chest = { { 0, 0.15, 0.99 }, { 1, 0, 0 } }, head = { { 0, -0.35, 0.94 }, { 1, 0, 0 } },
		rarm = "hold", larm = "hold",
		rleg = { { -0.04, 0.45, -0.89 }, { -0.04, 0.05, -1 } }, lleg = { { 0.04, 0.45, -0.89 }, { 0.04, 0.05, -1 } } },
	{ name = "Couche en arriere", angle = 66, seat = { 0, -0.6, -0.14 },
		hips = { { 0, -0.86, 0.5 }, { 1, 0, 0 } }, chest = { { 0, -0.78, 0.62 }, { 1, 0, 0 } }, head = { { 0, -0.45, 0.9 }, { 1, 0, 0 } },
		rarm = "hold", larm = "hold", rleg = "hold", lleg = "hold" },
	{ name = "Une main", angle = 64, seat = { 0, -0.67, -0.15 },
		hips = { { 0, -0.5, 0.87 }, { 1, 0, 0 } }, chest = { { -0.05, -0.36, 0.93 }, { 0.95, -0.25, 0 } }, head = { { 0, -0.35, 0.94 }, { 1, 0, 0 } },
		rarm = "hold", larm = { { -0.32, 0.12, -0.94 }, { -0.2, 0.36, -0.91 } }, rleg = "hold", lleg = "hold" },
	{ name = "Jambe en arriere", angle = 72, seat = { 0.03, 0, 0.42 },
		hips = { { 0, 0.25, 0.97 }, { 1, 0, 0 } }, chest = { { 0, 0.22, 0.97 }, { 1, 0, 0 } }, head = { { 0, -0.35, 0.94 }, { 1, 0, 0 } },
		rarm = "hold", larm = "hold",
		rleg = { { -0.05, 0.64, -0.77 }, { -0.06, 0.16, -0.98 } }, lleg = { { -0.12, -0.3, -0.95 }, { -0.1, -0.55, -0.83 } } },
}
local OPEN = { R = 30, L = 30 } -- degres par phalange, avant la mesure des doigts sur le guidon
-- on a quad the hand goes to the road behind the rear rack, not beside the wheel: it stands up a little more
do
	local wide = table.clone(TRICKS[1])
	wide.sway = true -- the hips may slide sideways to keep the hand on the bar
	wide.angle, wide.seat = 71, { -0.05, -0.72, -0.14 }
	wide.hips = { { 0, -0.95, 0.1 }, { 0.94, 0, 0.3 } }
	wide.chest = { { -0.1, -0.97, -0.2 }, { 0.1, 0.3, 0.95 } }
	wide.head = { { -0.1, -0.95, 0.1 }, { 0.6, 0, 0.75 } }
	wide.larm = { { -0.1, -0.3, -0.95 }, { 0, -0.15, -0.99 } }
	TRICKS[1].quad = wide
end
-- The game computes loose clothes and hair on its own seated pose, and they stay there when a trick moves the body:
-- the jacket tears open. With "sit" the body stays as the game puts it, and only the free arms move.
TRICKS[1].crouch = { name = "Main vers le sol", sit = true, angle = 64, larm = { { -0.4, -0.3, -0.87 }, { -0.2, -0.25, -0.95 } } }
TRICKS[2].crouch = { name = "Sans les mains", sit = true, angle = 62, rarm = { { 0.76, -0.2, -0.62 }, { 0.84, -0.1, -0.53 } }, larm = { { -0.76, -0.2, -0.62 }, { -0.84, -0.1, -0.53 } } }
TRICKS[3].crouch = { name = "Bras en l'air", sit = true, angle = 62, rarm = { { 0.6, 0.1, 0.79 }, { 0.35, 0.15, 0.92 } }, larm = { { -0.6, 0.1, 0.79 }, { -0.35, 0.15, 0.92 } } }
TRICKS[4].crouch = { name = "Bras ecartes", sit = true, angle = 66, rarm = { { 0.97, -0.15, 0.15 }, { 0.98, -0.05, 0.2 } }, larm = { { -0.97, -0.15, 0.15 }, { -0.98, -0.05, 0.2 } } }
TRICKS[5].crouch = { name = "Une main", sit = true, angle = 64, larm = { { -0.32, 0.12, -0.94 }, { -0.2, 0.36, -0.91 } } }
TRICKS[6].crouch = { name = "Poing en l'air", sit = true, angle = 68, larm = { { -0.55, 0.1, 0.83 }, { -0.15, 0.15, 0.98 } } }
for _, t in TRICKS do
	for _, side in { "rarm", "larm", "rleg", "lleg" } do
		t.crouch[side] = t.crouch[side] or "hold"
	end
	t.crouch.seat, t.crouch.hips, t.crouch.chest, t.crouch.head = t.seat, t.hips, t.chest, t.head
end
local LUCIA = "0x6B13B6B43F959856"
local SEATED = { [LUCIA] = true, ["0xFBF1DAE41545B75D"] = true } -- Lucia, Jason
local LOOSE = { [0xB82D0DBA] = true, [0x864B03AE] = true } -- jackets, hair
local HAT = 0x9925C067
local rig = { index = {}, ped = nil, base = nil, now = nil, live = false }

local function bone_list(p)
	if rig.ped ~= p then
		rig.ped, rig.index = p, {}
		for k, name in BONES do
			local i = ask("number", "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", p, vise.joaat(name))
			if i == nil or i < 0 then
				if k == "root" then
					i = 0
				else
					log("bone missing: " .. name)
					i = nil
				end
			end
			rig.index[k] = i
		end
		rig.knuckle = {}
		for hand, side in { rhand = "R", lhand = "L" } do
			rig.knuckle[hand] = ask("number", "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", p, vise.joaat("SKEL_" .. side .. "_Finger20"))
		end
		rig.fingers = {}
		for side in OPEN do
			rig.fingers[side] = {}
			for finger = 1, 4 do
				for joint = 0, 2 do
					local i = ask("number", "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", p, vise.joaat(string.format("SKEL_%s_Finger%d%d", side, finger, joint)))
					if i ~= nil and i > 0 then
						table.insert(rig.fingers[side], { i, joint })
					end
				end
			end
		end
	end
end

local function bone_at(p, v, k, r, f, u)
	local i = rig.index[k]
	if i == nil then
		return nil
	end
	local x, y, z = ask("number", "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
	local ox, oy, oz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, 0.0, 0.0, 0.0)
	if x == nil or ox == nil then
		return nil
	end
	local d = { x - ox, y - oy, z - oz }
	return { dot(d, r), dot(d, f), dot(d, u) }
end

local function capture(p, v, r, f, u)
	bone_list(p)
	local inv = qinv(qmatrix(r, f, u))
	local base = {}
	for k in BONES do
		local at = bone_at(p, v, k, r, f, u)
		local a, b, c = ask("number", "ENTITY::_GET_WORLD_ROTATION_OF_ENTITY_BONE", "h,i32->v3", p, rig.index[k] or 0)
		if at == nil or a == nil then
			return nil
		end
		base[k] = { at = at, q = qmul(inv, qeuler(a, b, c)) }
	end
	for hand, i in rig.knuckle do
		rig.index.tip = i
		local tip = if i > 0 then bone_at(p, v, "tip", r, f, u) else nil
		base[hand].tip = if tip then add(tip, base[hand].at, -1) else nil
	end
	rig.index.tip = nil
	return base
end

local LIMBS = {
	rarm = { "rarm", "rfore", "rhand", "spine2" }, larm = { "larm", "lfore", "lhand", "spine2" },
	rleg = { "rthigh", "rcalf", "rfoot", "root" }, lleg = { "lthigh", "lcalf", "lfoot", "root" },
}

local ARM_IK = { larm = 3, rarm = 4 }
local PARENT = { spine0 = "root", spine2 = "spine0", neck = "spine2", head = "neck" }
for _, l in LIMBS do
	PARENT[l[1]], PARENT[l[2]], PARENT[l[3]] = l[4], l[1], l[2]
end

-- Free fingers open until they are almost straight: the bend is read on the middle finger, then corrected.
local function open_fingers(p, side)
	local at, turn = {}, {}
	for n, name in { "Hand", "Finger20", "Finger21", "Finger22" } do
		local i = ask("number", "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", p, vise.joaat("SKEL_" .. side .. "_" .. name))
		if i == nil or i <= 0 then
			return
		end
		local x, y, z = ask("number", "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
		local a, b, c = ask("number", "ENTITY::_GET_WORLD_ROTATION_OF_ENTITY_BONE", "h,i32->v3", p, i)
		if x == nil or a == nil then
			return
		end
		at[n], turn[n] = { x, y, z }, qturn(qeuler(a, b, c), { 0, 0, 1 })
	end
	rig.curl = rig.curl or {}
	local c = rig.curl[side] or { 0, 0, 0 }
	for n = 1, 2 do
		local u, w = unit(add(at[n + 1], at[n], -1)), unit(add(at[n + 2], at[n + 1], -1))
		local bent = math.deg(math.atan2(dot(cross(u, w), turn[n + 1]), dot(u, w))) -- closed is negative
		c[n] = math.clamp(c[n] + math.clamp(-9 - bent, -20, 20) * 0.15, -20, 95)
	end
	c[3] = math.clamp(c[2] * 0.6, 0, 50)
	rig.curl[side] = c
end

local FOLLOW = 0.12 -- how fast the trick follows the game's own movements, per frame; faster once it is in place (rig.calm)

-- What the riding animation does under the trick, read back from the body itself.
local function watch(p, v, r, f, u)
	local seen = capture(p, v, r, f, u)
	if seen == nil then
		return false
	end
	local first = rig.own == nil
	local follow = FOLLOW + 0.5 * (rig.calm or 0)
	if first then
		rig.own, rig.off = {}, {}
	end
	-- where the game itself puts the hips, without the trick
	local seat = add(seen.root.at, rig.now.shift, -1)
	rig.seat = if first then seat else add(rig.seat, add(seat, rig.seat, -1), follow)
	for k, b in seen do
		local up = if PARENT[k] then seen[PARENT[k]] else nil
		local own = qmul(if up then qmul(qinv(up.q), b.q) else b.q, qinv(rig.now.q[k]))
		local off = if up then qturn(qinv(up.q), add(b.at, up.at, -1)) else { 0, 0, 0 }
		if first then
			rig.own[k], rig.off[k] = own, off
		else
			local o, s = rig.own[k], 1
			if o[1] * own[1] + o[2] * own[2] + o[3] * own[3] + o[4] * own[4] < 0 then
				s = -1
			end
			rig.own[k] = qnorm({ o[1] + (own[1] * s - o[1]) * follow, o[2] + (own[2] * s - o[2]) * follow, o[3] + (own[3] * s - o[3]) * follow, o[4] + (own[4] * s - o[4]) * follow })
			rig.off[k] = add(rig.off[k], add(off, rig.off[k], -1), follow)
		end
	end
	return true
end

-- A hand on the bar can turn around it: where the wrist goes, and the turn (degrees).
local function wrist(base, side)
	local hand = base[LIMBS[side][3]]
	local turn = if rig.grip then rig.grip[side] or 0 else 0
	if hand.tip == nil or turn == 0 then
		return hand.at, { 0, 0, 0, 1 }
	end
	local q = qaxis(1, 0, 0, turn)
	local palm = add({ 0, 0, 0 }, hand.tip, 0.8)
	return add(add(hand.at, palm), qturn(q, palm), -1), q
end

-- The distance really left between a hand and the bar is read on the body and taken back little by little.
local function hold_tight(p, v, t, r, f, u)
	rig.nudge = rig.nudge or {}
	for _, side in { "rarm", "larm" } do
		local n = rig.nudge[side] or { 0, 0, 0 }
		local at = if t[side] == "hold" then bone_at(p, v, LIMBS[side][3], r, f, u) else nil
		local miss = if at then add(wrist(rig.base, side), at, -1) else nil
		if miss and len(miss) < 0.2 then
			n = add(n, miss, 0.1)
			local l = len(n)
			if l > 0.12 then
				n = add({ 0, 0, 0 }, n, 0.12 / l)
			end
		else -- still on its way, or free
			n = add({ 0, 0, 0 }, n, 0.8)
		end
		rig.nudge[side] = n
	end
end

-- The tricks were set on Jason : lengths of his thigh and calf, in metres. Every other body is compared to his.
local THIGH, CALF = 0.458, 0.436

-- Standing tricks : how far the hips move so that the feet land where Jason's do, whatever the length of the legs.
local function leg_room(base, t)
	local room = { 0, 0, 0 }
	for _, side in { "rleg", "lleg" } do
		local want, l = t[side], LIMBS[side]
		if type(want) == "table" then
			local a = len(add(base[l[2]].at, base[l[1]].at, -1))
			local b = len(add(base[l[3]].at, base[l[2]].at, -1))
			room = add(room, unit(want[1]), (THIGH - a) / 2)
			room = add(room, unit(want[2]), (CALF - b) / 2)
		end
	end
	return room
end

-- Where every bone should point for a trick; pitch is the bike's angle over the ground.
local function solve(base, t, pitch, off)
	local P, at = {}, {}
	local flat = qaxis(1, 0, 0, -math.deg(pitch))
	local bars = add(add({ 0, 0, 0 }, base.rhand.at, 0.5), base.lhand.at, 0.5)
	local still = { 0, 0, 0, 1 }
	local shift = if t.sit then { 0, 0, 0 } else add(add(add(bars, t.seat), qturn(flat, leg_room(base, t))), base.root.at, -1)
	local function follow(k, anc)
		at[k] = add(at[anc], qturn(qmul(P[anc], base[anc].q), off[k]))
	end
	local function aim(up, right)
		up = unit(up)
		right = unit(add(right, up, -dot(right, up)))
		return qmatrix(right, { up[2] * right[3] - up[3] * right[2], up[3] * right[1] - up[1] * right[3], up[1] * right[2] - up[2] * right[1] }, up)
	end
	local hips = qmul(flat, aim(t.hips[1], t.hips[2]))
	local mid = { (base.rarm.at[1] + base.larm.at[1]) / 2, (base.rarm.at[2] + base.larm.at[2]) / 2, (base.rarm.at[3] + base.larm.at[3]) / 2 }
	local seated = aim(add(mid, base.spine0.at, -1), add(base.rarm.at, base.larm.at, -1))
	local chest = qmul(qmul(flat, aim(t.chest[1], t.chest[2])), qinv(seated))
	local side = if hips[1] * chest[1] + hips[2] * chest[2] + hips[3] * chest[3] + hips[4] * chest[4] < 0 then -1 else 1
	if t.sit then
		hips, chest, side = still, still, 1
	end
	local waist = qnorm({ hips[1] + chest[1] * side, hips[2] + chest[2] * side, hips[3] + chest[3] * side, hips[4] + chest[4] * side })
	for _ = 1, 12 do
		P.root = hips
		at.root = add(base.root.at, shift)
		P.spine0 = waist
		follow("spine0", "root")
		P.spine2 = chest
		follow("spine2", "spine0")
		local pull, most = nil, 0.001
		-- a hand on the bars never lets go: the body comes closer instead
		for _, side in { "rarm", "larm" } do
			if t[side] == "hold" then
				local l = LIMBS[side]
				follow(l[1], "spine2")
				local reach = (len(add(base[l[2]].at, base[l[1]].at, -1)) + len(add(base[l[3]].at, base[l[2]].at, -1))) * 0.965
				local gap = add(wrist(base, side), at[l[1]], -1)
				if len(gap) - reach > most then
					pull, most = unit(gap), len(gap) - reach
				end
			end
		end
		if pull == nil then
			break
		end
		if t.sway then
			shift = add(shift, pull, most)
		else
			local plane = math.max(math.sqrt(pull[2] ^ 2 + pull[3] ^ 2), 0.3)
			shift = add(shift, { 0, pull[2] / plane, pull[3] / plane }, most / plane)
		end
	end
	for name, l in LIMBS do
		local want = t[name]
		local anc = l[4]
		follow(l[1], anc)
		local up = add(base[l[2]].at, base[l[1]].at, -1)
		local low = add(base[l[3]].at, base[l[2]].at, -1)
		local a, b = len(up), len(low)
		local d1, d2
		local target, turned = base[l[3]].at, { 0, 0, 0, 1 }
		if want == "hold" and anc ~= "root" then
			target, turned = wrist(base, name)
			target = add(target, rig.nudge[name])
		end
		if want == "hold" then
			local gap = add(target, at[l[1]], -1)
			local d = math.clamp(len(gap), math.abs(a - b) + 0.02, (a + b) * 0.995)
			local dir = unit(gap)
			local along = (a * a + d * d - b * b) / (2 * d)
			local out = math.sqrt(math.max(0, a * a - along * along))
			-- the joint keeps bending the way it did on the seat
			local knee = up
			if anc == "root" then -- knees always bend towards the bars, a little outwards
				knee = { if name == "rleg" then 0.35 else -0.35, 1, 0.25 }
			else -- elbows drop behind and a little outwards
				knee = qturn(flat, { if name == "rarm" then 0.45 else -0.45, -0.5, -0.7 })
			end
			local pole = add(knee, dir, -dot(knee, dir))
			if len(pole) < 0.02 then
				pole = { if at[l[1]][1] > 0 then 1 else -1, 0, 0 }
			end
			local joint = add(add({ 0, 0, 0 }, dir, along), unit(pole), out)
			d1, d2 = joint, add(add({ 0, 0, 0 }, dir, d), joint, -1)
		else
			local hi, lo = want[1], want[2]
			d1, d2 = qturn(flat, unit(hi)), qturn(flat, unit(lo))
		end
		P[l[1]] = qmul(qbetween(qturn(P[anc], up), d1), P[anc])
		-- the elbow or knee is a hinge: the limb rolls until its hinge matches the bend, so it never twists
		local hinge, bend = qturn(P[l[1]], cross(up, low)), cross(unit(d1), unit(d2))
		if want == "hold" and len(bend) > 0.05 and len(hinge) > 0.05 * a * b then
			hinge, bend = unit(hinge), unit(bend)
			local axis = unit(d1)
			local roll = math.deg(math.atan2(dot(cross(hinge, bend), axis), dot(hinge, bend)))
			P[l[1]] = qmul(qaxis(axis[1], axis[2], axis[3], roll), P[l[1]])
		end
		at[l[2]] = add(at[l[1]], unit(d1), a)
		P[l[2]] = qmul(qbetween(qturn(P[l[1]], low), d2), P[l[1]])
		at[l[3]] = add(at[l[2]], unit(d2), b)
		P[l[3]] = if want == "hold" then turned else P[l[2]]
		if want == "hold" and anc ~= "root" then
			local now, rest = math.atan2(d2[3], d2[2]), math.atan2(low[3], low[2])
			local more = math.deg((now - rest + math.pi) % (2 * math.pi) - math.pi)
			rig.grip = rig.grip or {}
			local g = rig.grip[name] or 0
			rig.grip[name] = g + (math.clamp(more, -12, 45) - g) * 0.12
		end
		local tip = base[l[3]].tip
		if want ~= "hold" and tip then
			P[l[3]] = qmul(qbetween(qturn(P[l[2]], tip), d2), P[l[2]])
		end
	end
	P.head = if t.sit then still else qmul(flat, aim(t.head[1], t.head[2]))
	local h = P.head
	local way = if h[1] * chest[1] + h[2] * chest[2] + h[3] * chest[3] + h[4] * chest[4] < 0 then -1 else 1
	P.neck = qnorm({ h[1] + chest[1] * way, h[2] + chest[2] * way, h[3] + chest[3] * way, h[4] + chest[4] * way })
	local out = {}
	for k, turn in P do
		out[k] = qmul(turn, base[k].q)
	end
	return out, shift, at
end

-- The free hand looks for the real road: the arm stretches out a little until it touches.
local function reach_road(p, t, dt)
	if t == nil or not t.touch then
		rig.dip, rig.settle, rig.gap = math.max(0, (rig.dip or 0) - 0.3 * dt), 0, nil
		return
	end
	rig.settle = (rig.settle or 0) + dt
	if rig.settle < 0.5 or rig.index.lhand == nil then
		return
	end
	local x, y, z = ask("number", "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, rig.index.lhand)
	if x == nil then
		return
	end
	local out_z, out_n = buffer.create(16), buffer.create(32)
	local ok, hit = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z + 0.6, out_z, out_n)
	if ok and hit == true then
		local gap = z - buffer.readf32(out_z, 0) - 0.17
		if math.abs(gap) < 0.8 then
			rig.gap = gap
			rig.dip = math.clamp((rig.dip or 0) + math.clamp(gap * 3, -0.3, 0.3) * dt, 0, 0.12)
		end
	end
end

local function pose_clear(p)
	if rig.live then
		pcall(vise.anim.pose.clear, if valid(rig.ped) then rig.ped else p)
	end
	rig.live, rig.base, rig.now, rig.own, rig.off, rig.seat, rig.grip, rig.nudge = false, nil, nil, nil, nil, nil, nil, nil
end

local function pose(p, v, t, r, f, u, pitch, dt)
	if t == nil and rig.now == nil then
		return
	end
	if rig.base == nil then
		rig.base = rig.rest or capture(p, v, r, f, u)
		if rig.base == nil then
			return
		end
		rig.curl = nil
		rig.now = { shift = { 0, 0, 0 }, q = {} }
		for k in BONES do
			rig.now.q[k] = { 0, 0, 0, 1 }
		end
	end
	-- soft while a trick comes in, then tight, so that the hands stay on the bar when the game moves the body
	if rig.shown ~= t then
		rig.shown, rig.since = t, 0
	end
	rig.since = (rig.since or 0) + dt
	rig.calm = if t ~= nil then math.clamp((rig.since - 0.5) / 0.6, 0, 1) else 0
	local goal, shift, at, hands = {}, { 0, 0, 0 }, nil, {}
	if t ~= nil then
		if not watch(p, v, r, f, u) then
			return
		end
		hold_tight(p, v, t, r, f, u)
		local turns
		turns, shift, at = solve(rig.base, t, pitch, rig.off)
		shift = add(at.root, rig.seat, -1)
		for b, q in turns do
			local up = if PARENT[b] then turns[PARENT[b]] else nil
			goal[b] = qmul(qinv(rig.own[b]), if up then qmul(qinv(up), q) else q)
		end
		if t.sit then -- the body is left to the game, and so are the arms: it is only told where the free hands go
			for name in ARM_IK do
				if t[name] ~= "hold" then
					hands[name] = at[LIMBS[name][3]]
				end
			end
			goal, shift = {}, { 0, 0, 0 }
		end
	end
	local k = 1 - math.exp(-(5.5 + 34.5 * rig.calm) * dt)
	local far = len(rig.now.shift)
	rig.now.shift = add(rig.now.shift, add(shift, rig.now.shift, -1), k)
	local rows = {}
	for b, q in rig.now.q do
		local g = goal[b] or { 0, 0, 0, 1 }
		local s = if q[1] * g[1] + q[2] * g[2] + q[3] * g[3] + q[4] * g[4] < 0 then -1 else 1
		q = qnorm({ q[1] + (g[1] * s - q[1]) * k, q[2] + (g[2] * s - q[2]) * k, q[3] + (g[3] * s - q[3]) * k, q[4] + (g[4] * s - q[4]) * k })
		rig.now.q[b] = q
		far = math.max(far, 1 - math.abs(q[4]))
		rows[rig.index[b]] = { rot = { x = q[1], y = q[2], z = q[3], w = q[4] } }
	end
	-- the game moves these arms itself, so the sleeves come along; the hands start from the bar and go back to it
	rig.now.hands = rig.now.hands or {}
	for name, id in ARM_IK do
		local rest = rig.base[LIMBS[name][3]].at
		local now, to = rig.now.hands[name], hands[name]
		if to ~= nil or now ~= nil then
			now = add(now or rest, add(to or rest, now or rest, -1), 1 - math.exp(-(if to then 6 else 9) * dt))
			if to == nil and len(add(now, rest, -1)) < 0.06 then
				rig.now.hands[name] = nil
			else
				rig.now.hands[name] = now
				call("PED::SET_IK_TARGET", "h,i32,h,i32,v3,i32,i32,i32->", p, id, v, 0, now[1], now[2], now[3], 0, 150, 200)
				far = 1
			end
		end
	end
	if t == nil and far < 0.003 then
		pose_clear(p)
		return
	end
	for side, arm in { R = "rarm", L = "larm" } do
		local free = if t ~= nil and t[arm] ~= "hold" then 1 else 0
		rig.now[side] = (rig.now[side] or 0) + (free - (rig.now[side] or 0)) * k
		if free == 1 and rig.now[side] > 0.5 then
			open_fingers(p, side)
		end
		if rig.now[side] > 0.01 then
			for _, bone in rig.fingers[side] do
				local curl = if rig.curl and rig.curl[side] then rig.curl[side][bone[2] + 1] else OPEN[side]
				local q = qaxis(0, 0, 1, curl * rig.now[side])
				rows[bone[1]] = { rot = { x = q[1], y = q[2], z = q[3], w = q[4] } }
			end
		end
	end
	if (rig.dip or 0) > 0.002 and rig.off then
		for _, b in { "lfore", "lhand" } do
			local d = add({ 0, 0, 0 }, unit(rig.off[b]), rig.dip / 2)
			rows[rig.index[b]].pos = { x = d[1], y = d[2], z = d[3] }
		end
	end
	local s = rig.now.shift
	rows[rig.index.root].pos = { x = s[1], y = s[2], z = s[3] }
	local list = {}
	for b, row in rows do
		row.bone = b
		table.insert(list, row)
	end
	local ok, done, why = pcall(vise.anim.pose.set_many, p, list, { weight = 1.0, additive = true, ttl_ms = 400 })
	if (not ok or not done) and not refused.pose then
		refused.pose = true
		log("pose refused: " .. tostring(done) .. " " .. tostring(why))
	end
	rig.live = true
end

local st = { on = false, want = 0.0, bike = nil, trick = 0, sum = 0.0 }

local function steady(p, on)
	call("PED::SET_PED_CAN_BE_KNOCKED_OFF_VEHICLE", "h,i32->", p, if on then 1 else 0)
end

-- With the front wheel up the game stays in the gear it was in, against the rev limiter: the gears are changed here.
local function gears(v, flat, dt)
	local rev = ask("number", "0xC69FD0AC27EBDCDC", "h->f32", v)
	if rev == nil then
		return
	end
	if st.gear == nil then
		st.gears = ask("number", "VEHICLE::_GET_NUM_AVAILABLE_VEHICLE_GEARS", "h->i32", v) or 0
		if st.gears < 2 then
			return
		end
		st.gear, st.wait = 1, 0.4
		local ratio = rev / math.max(flat * 3.6, 1) -- turns of the engine per km/h: first is about 180 on a small bike
		if flat > 4 and ratio < 140 then
			st.gear = if ratio > 95 then 2 elseif ratio > 65 then 3 else 4
		end
		st.gear = math.min(st.gear, st.gears)
	end
	st.wait = math.max((st.wait or 0) - dt, 0)
	if st.wait > 0 then
		return
	end
	local want = st.gear
	if rev > 7100 and st.gear < st.gears then
		want = st.gear + 1
	elseif rev < 3400 and st.gear > 1 then
		want = st.gear - 1
	end
	if want ~= st.gear then
		if GEAR_DROP and want < st.gear then -- engine braking: the front wheel comes back down
			st.on = false
		end
		st.gear, st.wait = want, 0.6
		call("VEHICLE::_SET_VEHICLE_MAXIMUM_AND_MINIMUM_GEAR", "h,i32,i32->", v, want - 1, want - 1) -- the game counts them from 0
		pcall(vise.storage.set, "gear", want)
	end
end

local function gears_back(v)
	if st.gear ~= nil and valid(v) then
		call("VEHICLE::_SET_VEHICLE_MAXIMUM_AND_MINIMUM_GEAR", "h,i32,i32->", v, st.gears - 1, 0)
	end
	st.gear, st.wait = nil, nil
end
local function finish(why, p)
	gears_back(st.bike)
	if p ~= nil then
		steady(p, false)
		if why ~= "landed" then
			pose_clear(p)
		end
	end
	st.on, st.want, st.bike, st.trick, st.sum = false, 0.0, nil, 0, 0.0
	st.turn, st.swerve, st.nose, st.push, st.climb = 0.0, nil, nil, 0.0, 0.0
end

-- A swerve is a swing out to one side and back, then the same to the other: the heading ends where it began.
-- It always finishes both sides, and goes on while the button is held.
local function swerving(dt, speed, side, held)
	if st.swerve == nil then
		if not held then
			return nil
		end
		st.swerve, st.side = 0.0, if side < -0.3 then -1 else 1
	end
	st.swerve += dt / SWERVE_TIME
	if st.swerve >= 2 then
		if not held then
			st.swerve = nil
			return nil
		end
		st.swerve -= 2
	end
	local way = if st.swerve < 1 then st.side else -st.side
	return way * math.sin(st.swerve % 1 * 2 * math.pi) * math.clamp(18 / math.max(speed, 1), STEER_FAST, SWERVE)
end

-- The bike goes where its nose points: without this the back wheel slides on straight ahead.
local function carve(v, r, vx, vy, vz, dt)
	local nose, way = math.atan2(r[1], -r[2]), math.atan2(vy, vx)
	local off = (nose - way + math.pi) % (2 * math.pi) - math.pi
	if math.abs(off) > 1.0 then -- sliding or going backwards: left to the game
		return
	end
	local a = math.clamp(off, -3.0 * dt, 3.0 * dt)
	local c, s = math.cos(a), math.sin(a)
	call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", v, vx * c - vy * s, vx * s + vy * c, vz)
end

local function steering()
	local s = 0.0
	local ok, axis = pcall(vise.input.pad_axis, "LX")
	if ok and type(axis) == "number" then
		s = -axis
	end
	for key, way in { A = 1, Q = 1, LEFT = 1, D = -1, RIGHT = -1 } do
		local fine, down = pcall(vise.input.is_down, key)
		if fine and down then
			s = way
		end
	end
	return math.clamp(s, -1, 1)
end

-- Braking puts the front wheel down: the game's own brake control, or the usual key and trigger.
local function braking()
	for _, c in { "INPUT_VEH_BRAKE", "INPUT_VEH_HANDBRAKE" } do
		if ask("boolean", "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, vise.joaat(c)) == true then
			return true
		end
	end
	for _, k in { "S", "DOWN", "SPACE" } do
		local ok, down = pcall(vise.input.is_down, k)
		if ok and down == true then
			return true
		end
	end
	local ok, lt = pcall(vise.input.pad_axis, "LT")
	return ok and type(lt) == "number" and lt > 0.3
end

local function toggle(p)
	if st.on then
		st.on = false
		return
	end
	local v = my_bike(p)
	if v == nil then
		return
	end
	local speed = ask("number", "ENTITY::GET_ENTITY_SPEED", "h->f32", v) or 0.0
	if speed < MIN_SPEED then
		return
	end
	if not rig.live then
		local r, f, u = axes(v)
		rig.rest = if r then capture(p, v, r, f, u) else nil
	end
	st.on, st.bike, st.rider = true, v, p
	st.quad = quads[ask("string", "ENTITY::GET_ENTITY_MODEL", "h->u64", v) or ""] == true
	st.crouch = CROUCH == true or (CROUCH == "auto" and SEATED[string.gsub(string.upper(ask("string", "ENTITY::GET_ENTITY_MODEL", "h->u64", p) or ""), "^0X", "0x")] == true)
	steady(p, true)
end

local function next_trick(n)
	if not st.on then
		return
	end
	st.trick = n or (st.trick + 1) % (#TRICKS + 1)
end

local function ride(p, dt, swerve)
	local v = st.bike
	if v == nil then
		local b = if rig.live then my_bike(p) else nil
		if b then
			local r, f, u = axes(b)
			if r then
				pose(p, b, nil, r, f, u, 0, dt)
			end
		elseif rig.live then
			pose_clear(p)
		end
		return
	end
	if p ~= st.rider then -- another character was taken over in the middle of a trick
		if valid(st.rider) then
			steady(st.rider, false)
		end
		finish("other character", p)
		return
	end
	if my_bike(p) ~= v or ask("boolean", "ENTITY::IS_ENTITY_DEAD", "h->b", p) == true then
		finish("off the bike", p)
		return
	end
	local r, f, u = axes(v)
	if r == nil then
		finish("no axes", p)
		return
	end
	local vx, vy, vz = ask("number", "ENTITY::GET_ENTITY_VELOCITY", "h->v3", v)
	vx, vy, vz = vx or 0.0, vy or 0.0, vz or 0.0
	local flat = math.sqrt(vx * vx + vy * vy)
	if flat < 1.2 or braking() then
		st.on = false
	end
	if st.on and not st.quad then
		gears(v, flat, dt)
	end
	local slope = if flat > 3 then math.clamp(math.atan2(vz, flat), -0.4, 0.4) else 0.0
	-- past the vertical the nose points backwards: the up axis tells it
	local pitch = math.atan2(f[3], u[3])
	local t = if st.on then TRICKS[st.trick] else nil
	if t and st.crouch and t.crouch then
		t = t.crouch
	elseif t and st.quad and t.quad then
		t = t.quad
	end
	local goal = if st.on then math.rad(if t then t.angle else ANGLE) else 0.0
	pcall(reach_road, p, t, dt)
	pose(p, v, t, r, f, u, pitch, dt)
	if st.on and st.crouch and rig.rest and math.deg(pitch) > (if rig.fix then 45 else 56) then
		-- up on the back wheel the hands slip off the grips: the aim is corrected until the hand is really on the bar
		rig.fix = rig.fix or {}
		for name, id in ARM_IK do
			local hand = LIMBS[name][3]
			local free = rig.now and rig.now.hands and rig.now.hands[name]
			local seen = if free then nil else bone_at(p, v, hand, r, f, u)
			if seen then
				local at = rig.rest[hand].at
				local fix = add(rig.fix[name] or { if name == "rarm" then -0.35 else 0.35, -0.17, 0.06 }, add(at, seen, -1), 1 - math.exp(-10 * dt))
				for n = 1, 3 do
					fix[n] = math.clamp(fix[n], -0.45, 0.45)
				end
				rig.fix[name] = fix
				call("PED::SET_IK_TARGET", "h,i32,h,i32,v3,i32,i32,i32->", p, id, v, 0, at[1] + fix[1], at[2] + fix[2], at[3] + fix[3], 0, 150, 200)
			end
		end
	else
		rig.fix = nil
	end
	st.want += math.clamp(goal - st.want, -DROP * dt, LIFT * dt)
	if not st.on and pitch - slope < 0.1 then
		finish("landed", p)
		return
	end
	st.climb = (st.climb or 0) + (vz - (st.climb or 0)) * (1 - math.exp(-dt / 0.8))
	local side = steering()
	st.turn = (st.turn or 0) + (side - (st.turn or 0)) * (1 - math.exp(-9 * dt))
	local spin = st.turn * math.clamp(GRIP / math.max(flat, 1), STEER_FAST, STEER)
	spin = swerving(dt, flat, side, swerve and st.on) or spin
	local miss = st.want + slope - pitch
	st.sum = math.clamp(st.sum + miss * dt * 8.0, -1.2, 1.2)
	local rate_p = math.clamp(miss * 9.0 + st.sum, -4.0, 4.0)
	local rate_r = math.clamp((r[3] - math.clamp(spin * flat * 0.015, -0.2, 0.2)) * 6.0, -3.0, 3.0)
	-- leaning a raised bike also swings its nose: that part is taken back, so it turns the right way at once
	-- The back tyre holds the turn back: the turn really made is measured, and what is missing is added.
	local nose = math.atan2(r[2], r[1])
	local made = if st.nose then ((nose - st.nose + math.pi) % (2 * math.pi) - math.pi) / dt else 0.0
	st.nose = nose
	st.push = math.clamp((st.push or 0) + (spin - made) * 5 * dt, -2.5, 2.5)
	local yaw = spin + st.push - f[3] * rate_r
	call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", v,
		r[1] * rate_p + f[1] * rate_r, r[2] * rate_p + f[2] * rate_r, r[3] * rate_p + f[3] * rate_r + yaw)
	if math.abs(spin) > 0.05 and flat > 2 then
		carve(v, r, vx, vy, math.min(vz, math.max(st.climb, 0)), dt) -- never faster upwards than the road: a small hop would grow at every frame
	end
end

-- Loose jackets and hair are simulated by the game at the seated place and tear off when the body moves.
-- For the time of a wheelie Lucia rides without them, with a cap on; her own outfit is copied first and put back after.
local wear = {}
local function outfit(p)
	local set = ask("number", "MISC::_REQUEST_OUTFIT_COLLECTION", "->u32")
	if set == nil then
		return nil
	end
	if ask("boolean", "MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,u32->b", p, set) ~= true then
		call("MISC::_RELEASE_OUTFIT_COLLECTION", "u32->", set)
		return nil
	end
	return set
end
local function put_on(p, set)
	local look = ask("string", "MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "u32->h", set)
	if look == nil or ask("boolean", "MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", look) ~= true then
		return false
	end
	call("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", p, look, false)
	return true
end
local function pieces(p)
	local out = {}
	local ok, at = pcall(vise.native.call, "PED::_GET_EQUIPPED_ITEM_KIT_DATA_FOR_PED", "h->u64", p)
	local fine, head = pcall(vise.memory.read, if ok then at else nil, 0x28)
	local count = if fine and head then buffer.readu32(head, 8) else 0
	if count > 0 and count <= 64 then
		local good, data = pcall(vise.memory.read, at, 0x28 + count * 16)
		if good and data then
			for i = 0, count - 1 do
				table.insert(out, { buffer.readu32(data, 0x28 + i * 16), buffer.readu32(data, 0x30 + i * 16) })
			end
		end
	end
	return out
end
local function undress(p)
	local worn = pieces(p)
	if #worn == 0 then
		return
	end
	local own = outfit(p)
	local set = if own then outfit(p) else nil
	if set == nil then
		if own then
			call("MISC::_RELEASE_OUTFIT_COLLECTION", "u32->", own)
		end
		return
	end
	local hat = false
	for _, piece in worn do
		if LOOSE[piece[2]] then
			call("MISC::_REMOVE_OUTFIT_COLLECTION_ITEM", "u32,u32->b", set, piece[1])
		end
		hat = hat or piece[2] == HAT
	end
	if not hat then
		call("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "u32,u64->b", set, CAP)
	end
	call("VISE::_LOAD_OUTFIT_COLLECTION", "u32->b", own)
	call("VISE::_LOAD_OUTFIT_COLLECTION", "u32->b", set)
	wear = { ped = p, own = own, set = set, wait = 0.0, down = 0.0 }
end
-- What Lucia rides in: the game's own black one-piece sport suit. The game takes off what a piece replaces, but the suit
-- alone leaves shirts on: a top and jeans go on first to push everything else off, then the suit takes their place.
local RIDING = { suit = 0x60740E83, with = { 0xEC90AA99, 0xD88C531C }, off = { [0xB82D0DBA] = true, [0x70D4BE6A] = true, [0xF8BB65BE] = true, [0xF964BFB7] = true }, look = 0.0, seat = 0.0 }
local function ride_wear(p)
	local worn = pieces(p)
	if #worn == 0 then return end
	for _, piece in worn do
		if piece[1] == RIDING.suit then return end -- already in it: nothing to change, nothing to give back
	end
	local own = outfit(p)
	local set = if own then outfit(p) else nil
	if set == nil then
		if own then call("MISC::_RELEASE_OUTFIT_COLLECTION", "u32->", own) end
		return
	end
	for _, piece in worn do
		if RIDING.off[piece[2]] then call("MISC::_REMOVE_OUTFIT_COLLECTION_ITEM", "u32,u32->b", set, piece[1]) end
	end
	for _, item in RIDING.with do
		call("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "u32,u64->b", set, string.format("0x44E21C90%08X", item))
	end
	call("VISE::_LOAD_OUTFIT_COLLECTION", "u32->b", own)
	call("VISE::_LOAD_OUTFIT_COLLECTION", "u32->b", set)
	wear = { ped = p, own = own, set = set, wait = 0.0, down = 0.0, riding = true, suit = 0.45 }
end
local function ride_suit(p)
	local set = outfit(p)
	if set == nil then return end
	for _, item in RIDING.with do
		call("MISC::_REMOVE_OUTFIT_COLLECTION_ITEM", "u32,u32->b", set, item)
	end
	call("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "u32,u64->b", set, string.format("0x44E21C90%08X", RIDING.suit))
	call("VISE::_LOAD_OUTFIT_COLLECTION", "u32->b", set)
	wear.set, wear.wait = set, 0.0
end
local function redress()
	if wear.own ~= nil and valid(wear.ped) and wear.set == nil and not put_on(wear.ped, wear.own) then
		return false
	end
	for _, set in { wear.own or false, wear.set or false } do
		if set then
			call("MISC::_RELEASE_OUTFIT_COLLECTION", "u32->", set)
		end
	end
	wear = {}
	return true
end
local function clothes(p, up, dt)
	if BODY then
		RIDING.look -= dt
		if RIDING.look <= 0 then
			RIDING.look = 0.5
			RIDING.on = my_bike(p) ~= nil
			RIDING.seat = if RIDING.on then RIDING.seat + 0.5 else 0
			if wear.ped == nil and RIDING.seat >= 1 and not up and string.upper(ask("string", "ENTITY::GET_ENTITY_MODEL", "h->u64", p) or "") == string.upper(LUCIA) then
				ride_wear(p)
			end
		end
		up = RIDING.on
	end
	if wear.ped == nil and BODY then return end
	if wear.ped == nil then
		if up and CLOTHES and CROUCH == false and string.upper(ask("string", "ENTITY::GET_ENTITY_MODEL", "h->u64", p) or "") == string.upper(LUCIA) then
			undress(p)
		end
		return
	end
	if wear.set ~= nil then -- the riding outfit is still loading
		wear.wait += dt
		if put_on(wear.ped, wear.set) then
			call("MISC::_RELEASE_OUTFIT_COLLECTION", "u32->", wear.set)
			wear.set = nil
		elseif wear.wait > 6 then
			redress()
		end
		return
	end
	if wear.suit ~= nil then -- the first pieces are on: now the suit
		wear.suit -= dt
		if wear.suit <= 0 then
			wear.suit = nil
			ride_suit(wear.ped)
		end
		return
	end
	wear.down = if up and p == wear.ped then 0 else wear.down + dt
	if wear.down > (if wear.riding then 6 else 1.2) then
		redress()
	end
end
-- Over the bars: the bike stops dead, the rider goes over the front in a somersault and lands on the feet.
local FLIP_STOP, FLIP_AIR, FLIP_UP = 0.32, 0.72, 0.62 -- seconds: braking, in the air, standing back up
-- the way over, in moments: shoulders in front of and above the handlebar (m), turn of the body, hips, knees, back (degrees)
local FLIP_WAY = {
	{ 0.24, -0.02, 0.36, 118, 80, 75, 30 },
	{ 0.5, 0.33, 0.12, 188, 18, 20, 5 },
	{ 0.75, 0.5, 0.2, 278, 50, 45, 20 },
}
local FLIP_FAR = 1.45 -- where it lands, in front of the handlebar (m)
local FLIP_LAND = { 353, 28, 40, 14 } -- the feet touch the road
local FLIP_DEEP = { 356, 42, 62, 26 } -- the knees have taken the landing
local flip, flip_wait, flip_slow = nil, nil, 1
local function ground(x, y, z)
	local out_z, out_n = buffer.create(16), buffer.create(32)
	local ok, hit = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z, out_z, out_n)
	return if ok and hit == true then buffer.readf32(out_z, 0) else nil
end
-- Is there room to go over? Walls, vehicles, people, a low ceiling or a drop in front: the rider stays on the bike.
local WALLS, THINGS = 1 + 16 + 256, 1 + 2 + 4 + 8 + 16 + 64 + 256
local ray_hit, ray_at, ray_way, ray_who = buffer.create(16), buffer.create(16), buffer.create(16), buffer.create(16)
local function blocked(v, a, b, what)
	local ok, id = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE", "v3,v3,i32,h,i32->i32", a[1], a[2], a[3], b[1], b[2], b[3], what, v, 4)
	if not ok or type(id) ~= "number" or id == 0 then return false end
	buffer.fill(ray_hit, 0, 0)
	local fine, state = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,i32->i32", id, ray_hit, ray_at, ray_way, ray_who, 0)
	return fine and state == 2 and buffer.readu8(ray_hit, 0) ~= 0
end
local FLIP_ROOM = 0.45 -- free space kept past the landing (m)
local function flip_room(m, fx, fy)
	local b, far = m.bar, FLIP_FAR + FLIP_ROOM
	if m.floor < b[3] - 2.2 then return "drop" end
	for _, side in { 0, -0.3, 0.3 } do
		local x, y = b[1] + fy * side, b[2] - fx * side
		for _, h in { { -0.35, 0.5 }, { 0.05, 1.0 }, { 0.5, 1.6 } } do -- height at the bar, height above the road where it lands
			if blocked(m.v, { x + fx * 0.1, y + fy * 0.1, b[3] + h[1] }, { x + fx * far, y + fy * far, m.floor + h[2] }, THINGS) then return "front" end
		end
	end
	if blocked(m.v, { b[1] + fx * 0.2, b[2] + fy * 0.2, b[3] + 0.4 }, { b[1] + fx * 0.2, b[2] + fy * 0.2, b[3] + 1.6 }, WALLS) then return "ceiling" end
	return nil
end
local function flip_end(p)
	local m = flip
	flip = nil
	if m == nil then return end
	if valid(m.v) then
		call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", m.v, false)
	end
	if valid(m.p) then
		pcall(vise.anim.pose.clear, m.p)
		call("ENTITY::SET_ENTITY_COLLISION", "h,b,b->", m.p, true, true)
		call("PED::SET_PED_CAN_RAGDOLL", "h,b->", m.p, true)
		call("PED::SET_PED_LEG_IK_MODE", "h,i32->", m.p, 2)
	end
end
local FLIP_SPEED = 4 -- m/s; slower than that, brake and exit is the game's normal way off
local function flip_start(p, slow)
	local v = my_bike(p)
	if flip ~= nil or v == nil then return end
	if st.bike ~= nil or rig.live then -- in a wheelie: the front wheel comes down first
		st.on, flip_wait = false, 2.5
		return
	end
	local r, f = axes(v)
	local speed = ask("number", "ENTITY::GET_ENTITY_SPEED", "h->f32", v) or 0
	if r == nil or speed < (if slow then 0.5 else FLIP_SPEED) then return end
	local _, _, u = axes(v)
	local grips = capture(p, v, r, f, u)
	if grips == nil then return end
	-- a wall within the braking distance: plain braking, no flip
	local gx, gy, gz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, 0, grips.rhand.at[2], grips.rhand.at[3])
	local far = speed * FLIP_STOP * 0.5 + FLIP_FAR + FLIP_ROOM
	if gx ~= nil and blocked(v, { gx, gy, gz }, { gx + f[1] * far, gy + f[2] * far, gz + f[3] * far }, WALLS) then
		log("flip refused: wall")
		return
	end
	flip = { p = p, v = v, grips = grips, t = 0, speed = speed, h = math.atan2(-f[1], f[2]) }
end
-- For the whole flight the body is posed bone by bone from the seated pose it starts in: the game goes through
-- its own sitting, standing and falling moves meanwhile, and none of them may show.
local FLIP_BONES = { -- bone, its parent, the bone it points to
	{ "SKEL_Pelvis", "root" }, { "SKEL_Spine_Root", "root" },
	{ "SKEL_Spine0", "SKEL_Spine_Root", "SKEL_Spine1" }, { "SKEL_Spine1", "SKEL_Spine0", "SKEL_Spine2" }, { "SKEL_Spine2", "SKEL_Spine1", "SKEL_Spine3" },
	{ "SKEL_Spine3", "SKEL_Spine2", "SKEL_Spine4" }, { "SKEL_Spine4", "SKEL_Spine3", "SKEL_Spine5" }, { "SKEL_Spine5", "SKEL_Spine4", "SKEL_Neck0" },
	{ "SKEL_Neck0", "SKEL_Spine5" }, { "SKEL_Neck1", "SKEL_Neck0" }, { "SKEL_Neck2", "SKEL_Neck1" }, { "SKEL_Head", "SKEL_Neck2" },
	{ "SKEL_R_Clavicle", "SKEL_Spine5" }, { "SKEL_L_Clavicle", "SKEL_Spine5" },
	{ "SKEL_R_Thigh", "SKEL_Pelvis", "SKEL_R_Calf" }, { "SKEL_R_Calf", "SKEL_R_Thigh", "SKEL_R_Foot" }, { "SKEL_R_Foot", "SKEL_R_Calf" },
	{ "SKEL_L_Thigh", "SKEL_Pelvis", "SKEL_L_Calf" }, { "SKEL_L_Calf", "SKEL_L_Thigh", "SKEL_L_Foot" }, { "SKEL_L_Foot", "SKEL_L_Calf" },
	{ "SKEL_R_UpperArm", "SKEL_R_Clavicle", "SKEL_R_Forearm" }, { "SKEL_R_Forearm", "SKEL_R_UpperArm", "SKEL_R_Hand" }, { "SKEL_R_Hand", "SKEL_R_Forearm" },
	{ "SKEL_L_UpperArm", "SKEL_L_Clavicle", "SKEL_L_Forearm" }, { "SKEL_L_Forearm", "SKEL_L_UpperArm", "SKEL_L_Hand" }, { "SKEL_L_Hand", "SKEL_L_Forearm" },
}
local FLIP_STAND = { 0, -0.03, 0.04 } -- the root bone of somebody standing, from the middle of the body
local function smooth(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
local function between(a, b, k)
	local o = if a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4] < 0 then -k else k
	return qnorm({ a[1] * (1 - k) + b[1] * o, a[2] * (1 - k) + b[2] * o, a[3] * (1 - k) + b[3] * o, a[4] * (1 - k) + b[4] * o })
end
local function flip_read(p, m, name, inv, r, f, u, ox, oy, oz)
	local i = m.index[name]
	local x, y, z = ask("number", "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, i)
	local a, b, c = ask("number", "ENTITY::_GET_WORLD_ROTATION_OF_ENTITY_BONE", "h,i32->v3", p, i)
	if x == nil or a == nil then return nil end
	local d = { x - ox, y - oy, z - oz }
	return { at = { dot(d, r), dot(d, f), dot(d, u) }, q = qmul(inv, qeuler(a, b, c)) }
end
-- the seated pose: how each bone sits on its parent, and which way it points
local function flip_seat(p, m)
	local r, f, u = axes(p)
	local ox, oy, oz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", p, 0.0, 0.0, 0.0)
	if r == nil or ox == nil then return false end
	local inv, seen = qinv(qmatrix(r, f, u)), {}
	m.index = { root = 0 }
	seen.root = flip_read(p, m, "root", inv, r, f, u, ox, oy, oz)
	for _, b in FLIP_BONES do
		local i = ask("number", "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", p, vise.joaat(b[1]))
		if i == nil or i < 0 then
			log("bone missing: " .. b[1])
			return false
		end
		m.index[b[1]] = i
		seen[b[1]] = flip_read(p, m, b[1], inv, r, f, u, ox, oy, oz)
	end
	m.rest, m.along, m.from, m.last, m.seen = {}, {}, {}, {}, seen
	for _, b in FLIP_BONES do
		local s = seen[b[1]]
		if s == nil or seen.root == nil then return false end
		if b[2] then m.rest[b[1]], m.from[b[1]] = qmul(qinv(seen[b[2]].q), s.q), qturn(qinv(seen[b[2]].q), add(s.at, seen[b[2]].at, -1)) end
		if b[3] then m.along[b[1]] = qturn(qinv(s.q), add(seen[b[3]].at, s.at, -1)) end
	end
	m.thigh, m.calf = len(m.along.SKEL_R_Thigh), len(m.along.SKEL_R_Calf)
	return true
end
-- where the hips are when the feet stand still on the road: how far back, how much lower than standing
local function flip_legs(m, hip, knee, tilt)
	local a, b = math.rad(hip - tilt), math.rad(hip - knee - tilt)
	return m.thigh * math.sin(a) + m.calf * math.sin(b), m.thigh * (1 - math.cos(a)) + m.calf * (1 - math.cos(b))
end
local function flip_body(p, m, s, c, shift, tilt, arms, flat, hold, place)
	local hip, knee, back = c[1], c[2], c[3]
	local lean_q = qaxis(1, 0, 0, -tilt)
	local function lean(deg, side, down)
		local a = math.rad(deg)
		return qturn(lean_q, { side, math.sin(a), down * math.cos(a) })
	end
	local want = {
		SKEL_R_Thigh = lean(hip, 0.1, -1), SKEL_R_Calf = lean(hip - knee, 0.04, -1),
		SKEL_L_Thigh = lean(hip, -0.1, -1), SKEL_L_Calf = lean(hip - knee, -0.04, -1),
		SKEL_R_UpperArm = qturn(lean_q, { 0.45, 0.55, -0.7 }), SKEL_R_Forearm = qturn(lean_q, { 0.15, 0.85, -0.3 }),
		SKEL_L_UpperArm = qturn(lean_q, { -0.45, 0.55, -0.7 }), SKEL_L_Forearm = qturn(lean_q, { -0.15, 0.85, -0.3 }),
	}
	for n = 0, 5 do want["SKEL_Spine" .. n] = lean(back * (0.5 + 0.1 * n), 0, 1) end
	local inn = smooth(s / 0.22)
	local still = { 0, 0, 0, 1 }
	local root = qmul(lean_q, between(m.seen.root.q, still, smooth(s / 0.4)))
	local at = add(m.seen.root.at, add(FLIP_STAND, m.seen.root.at, -1), smooth(s / 0.4))
	at = add(at, shift)
	local world = { root = root }
	local list = { { bone = 0, rot = { x = root[1], y = root[2], z = root[3], w = root[4] }, pos = { x = at[1], y = at[2], z = at[3] } } }
	-- the hands hold the bar: shoulder, elbow and wrist are worked out from where the bar is seen from the body
	local spot, reach = { root = at }, {}
	if place then
		local a = math.rad(place[4])
		local fx, fy = -math.sin(m.h), math.cos(m.h)
		local r, f, u = { fy, -fx, 0 }, { fx * math.cos(a), fy * math.cos(a), -math.sin(a) }, { fx * math.sin(a), fy * math.sin(a), math.cos(a) }
		local inv = qinv(qmatrix(r, f, u))
		for side, g in m.bars do
			local d = add(g.at, place, -1)
			reach[side] = { at = { dot(d, r), dot(d, f), dot(d, u) }, q = qmul(inv, g.q) }
		end
	end
	local function hold_bar(side, name)
		local T, S = reach[side].at, spot["SKEL_" .. side .. "_UpperArm"]
		local one, two = len(m.along["SKEL_" .. side .. "_UpperArm"]), len(m.along["SKEL_" .. side .. "_Forearm"])
		local line = add(T, S, -1)
		local d = math.clamp(len(line), 0.12, (one + two) * 0.995)
		local n = unit(line)
		local out = if side == "R" then 1 else -1
		local seat = add(m.seen["SKEL_" .. side .. "_Forearm"].at, m.seen["SKEL_" .. side .. "_UpperArm"].at, -1)
		local pole = add({ 0, 0, 0 }, unit(add(seat, n, -dot(seat, n))), 1 - inn)
		pole = add(pole, { out, 0.15, -0.35 }, inn)
		pole = unit(add(pole, n, -dot(pole, n)))
		local x = (one * one - two * two + d * d) / (2 * d)
		local h = math.sqrt(math.max(0, one * one - x * x))
		local elbow = add(add(S, n, x), pole, h)
		return if string.find(name, "Upper") then add(elbow, S, -1) else add(add(S, n, d), spot[name], -1)
	end
	for _, b in FLIP_BONES do
		local name, up = b[1], b[2]
		local side = string.match(name, "SKEL_(%a)_")
		local part = if string.find(name, "Hand") then "hand" elseif string.find(string.lower(name), "arm") then "arm" else nil
		local q = qmul(world[up], m.rest[name])
		spot[name] = add(spot[up], qturn(world[up], m.from[name]))
		if part and reach[side] then
			if part == "arm" then
				q = qmul(qbetween(qturn(q, m.along[name]), hold_bar(side, name)), q)
			else -- the wrist stays on the grip as far as it can bend
				local g = reach[side].q
				local bend = 2 * math.deg(math.acos(math.clamp(math.abs(q[1] * g[1] + q[2] * g[2] + q[3] * g[3] + q[4] * g[4]), 0, 1)))
				q = between(q, g, math.min(1, 65 / math.max(bend, 1)))
			end
			m.last[name] = qmul(qinv(world[up]), q)
		elseif part then -- let go: from the bar to the arms held out in front
			if want[name] then
				q = qmul(qbetween(qturn(q, m.along[name]), want[name]), q)
			end
			q = qmul(world[up], between(m.last[name] or m.rest[name], qmul(qinv(world[up]), q), arms))
		elseif want[name] then
			q = between(q, qmul(qbetween(qturn(q, m.along[name]), want[name]), q), inn)
		elseif flat > 0 and string.find(name, "Foot") then -- the soles lie flat on the road, as they did on the pegs
			q = between(q, qmul(qaxis(1, 0, 0, m.lean or 0), m.seen[name].q), flat)
		end
		world[name] = q
		local g = qmul(qinv(world[up]), q)
		table.insert(list, { bone = m.index[name], rot = { x = g[1], y = g[2], z = g[3], w = g[4] } })
	end
	local ok, done, why = pcall(vise.anim.pose.set_many, p, list, { weight = math.max(hold, 0.001), additive = false, ttl_ms = 400 })
	if not ok or done == false then log("flip pose refused: " .. tostring(if ok then why else done)) end
end
-- a smooth line through all the moments, without stopping at any
local function flip_at(way, s)
	local n = 1
	while n < #way - 1 and s > way[n + 1][1] do n += 1 end
	local a, b = way[n], way[n + 1]
	local before, after = way[n - 1] or a, way[n + 2] or b
	local d = b[1] - a[1]
	local k = math.clamp((s - a[1]) / d, 0, 1)
	local out = {}
	for c = 2, 7 do
		local ga = (b[c] - before[c]) / (b[1] - before[1]) * d
		local gb = (after[c] - a[c]) / (after[1] - a[1]) * d
		if n == 1 then ga = (b[c] - a[c]) * 0.6 end
		out[c - 1] = a[c] * (2 * k ^ 3 - 3 * k ^ 2 + 1) + ga * (k ^ 3 - 2 * k ^ 2 + k) + b[c] * (3 * k ^ 2 - 2 * k ^ 3) + gb * (k ^ 3 - k ^ 2)
	end
	return out
end
local TORSO = 0.5 -- from the hips to the shoulders
local function flip_ride(p, dt)
	local m = flip
	if p ~= m.p or not valid(m.v) or ask("boolean", "ENTITY::IS_ENTITY_DEAD", "h->b", p) == true then
		flip_end(p)
		return
	end
	m.t += dt * flip_slow
	local fx, fy = -math.sin(m.h), math.cos(m.h)
	if m.bar == nil then
		local left = math.max(0, 1 - m.t / FLIP_STOP)
		local ease = left * left * (3 - 2 * left)
		local _, _, vz = ask("number", "ENTITY::GET_ENTITY_VELOCITY", "h->v3", m.v)
		call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", m.v, fx * m.speed * ease, fy * m.speed * ease, math.min(vz or 0, 0))
		if left > 0 then return end		local x, y, z = ask("number", "ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
		local g = add(add({ 0, 0, 0 }, m.grips.rhand.at, 0.5), m.grips.lhand.at, 0.5)
		local bx, by, bz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", m.v, g[1], g[2], g[3])
		if x == nil or bx == nil then flip_end(p) return end
		m.bar = { bx, by, bz }
		m.floor = ground(bx + fx * FLIP_FAR, by + fy * FLIP_FAR, bz + 0.6) or bz - 1.1
		local why = flip_room(m, fx, fy)
		if why ~= nil then -- the bike has stopped and the rider stays on it
			log("flip refused: " .. why)
			flip_end(p)
			return
		end
		if not flip_seat(p, m) then flip_end(p) return end
		local br, bf, bu = axes(m.v)
		if br == nil then flip_end(p) return end
		m.bars = {}
		for side, hand in { R = "rhand", L = "lhand" } do
			local o = m.grips[hand].at
			local gx, gy, gz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", m.v, o[1], o[2], o[3])
			if gx == nil then flip_end(p) return end
			m.bars[side] = { at = { gx, gy, gz }, q = qmul(qmatrix(br, bf, bu), m.grips[hand].q) }
		end
		local tilt = FLIP_LAND[1] - 360
		local back, low = flip_legs(m, FLIP_LAND[2], FLIP_LAND[3], tilt)
		local a = math.rad(tilt)
		m.way = {
			{ 0, (x - bx) * fx + (y - by) * fy, z - bz + TORSO, 0, 60, 80, 15 },
			FLIP_WAY[1], FLIP_WAY[2], FLIP_WAY[3],
			{ 1, FLIP_FAR - back + TORSO * math.sin(a), m.floor + 1.0 - low - bz + TORSO * math.cos(a), table.unpack(FLIP_LAND) },
		}
		m.side = { x - bx - fx * ((x - bx) * fx + (y - by) * fy), y - by - fy * ((x - bx) * fx + (y - by) * fy) }
		m.t, m.s, m.fix = 0, 0, {}
		call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", m.v, true)
		call("PED::SET_PED_CAN_RAGDOLL", "h,b->", p, false)
		call("PED::SET_PED_LEG_IK_MODE", "h,i32->", p, 0) -- or the game lifts the hips to put the feet down, and the clothes go up with them
	end
	-- the push off the seat builds up instead of starting at full speed
	local rate = math.min(1, 0.35 + m.t / 0.22 * 0.65) * flip_slow / FLIP_AIR
	m.s += dt * rate
	local s = m.s
	local b = m.bar
	local arms = math.clamp((s - 0.78) / 0.18, 0, 1)
	if s < 1 then
		local w = flip_at(m.way, s)
		local a = math.rad(w[3])
		m.lean = if w[3] > 270 then w[3] - 360 else 0
		local hx, hz = w[1] - TORSO * math.sin(a), w[2] - TORSO * math.cos(a)
		local off = math.max(0, 1 - s * 3)
		call("ENTITY::SET_ENTITY_COLLISION", "h,b,b->", p, false, false)
		local place = { b[1] + fx * hx + m.side[1] * off, b[2] + fy * hx + m.side[2] * off, b[3] + hz, w[3] }
		call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, place[1], place[2], place[3], false, false, false, 0.0)
		call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", p, -a, 0.0, m.h, 2, true)
		call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", p, 0.0, 0.0, 0.0)
		flip_body(p, m, s, { w[4], w[5], w[6] }, { 0, 0, 0 }, 0, smooth(arms), smooth((s - 0.85) / 0.15), 1, if s < 0.78 then place else nil)
	else
		local k = math.clamp((s - 1) / FLIP_UP, 0, 1)
		local c = {}
		if k < 0.28 then
			local d = 1 - (1 - k / 0.28) ^ 2
			for n = 1, 4 do c[n] = FLIP_LAND[n] + (FLIP_DEEP[n] - FLIP_LAND[n]) * d end
		else
			local d = smooth((k - 0.28) / 0.5)
			for n = 1, 4 do c[n] = FLIP_DEEP[n] + ((if n == 1 then 360 else 0) - FLIP_DEEP[n]) * d end
		end
		local tilt = c[1] - 360
		local back, low = flip_legs(m, c[2], c[3], tilt)
		if k < 0.62 then -- the whole character goes down with the knees: loose clothes follow it, not the pose
			m.lean = tilt
			call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, b[1] + fx * (FLIP_FAR - back), b[2] + fy * (FLIP_FAR - back), m.floor + 1.0 - low, false, false, false, 0.0)
			call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", p, -math.rad(tilt), 0.0, m.h, 2, true)
			call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", p, 0.0, 0.0, 0.0)
			flip_body(p, m, 1, { c[2], c[3], c[4] }, { 0, 0, 0 }, 0, 1, 1, 1)
		else -- nearly up: the game takes its character back, standing on the road
			if not m.down then
				m.down, m.lean = true, 0
				call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", p, b[1] + fx * FLIP_FAR, b[2] + fy * FLIP_FAR, m.floor + 1.0, false, false, false, 0.0)
				call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", p, 0.0, 0.0, m.h, 2, true)
				call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", p, 0.0, 0.0, 0.0)
				call("ENTITY::SET_ENTITY_COLLISION", "h,b,b->", p, true, true)
			end
			flip_body(p, m, 1, { c[2], c[3], c[4] }, { 0, -back, -low }, tilt, 1, 1, 1 - smooth((k - 0.66) / 0.34))
		end
	end
	if s >= 1 + FLIP_UP then
		call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", p, 0.0, 0.0, m.h, 2, true)
		flip_end(p)
	end
end
-- 360 on the front wheel: the brake lifts the back, the whole bike turns once around the front tyre, then comes back down and rolls on.
local TOUR = { speed = 4, angle = 47, up = 0.6, turn = 2.1, brake = 11, slide = 1.7, away = 4, lean = 6 }
local tour, tour_wait = nil, nil
local function tour_end(p)
	local m = tour
	tour = nil
	if m ~= nil and valid(m.p) then
		steady(m.p, false)
	end
end
local function tour_start(p, slow)
	local v = my_bike(p)
	if tour ~= nil or flip ~= nil or v == nil then return end
	if quads[ask("string", "ENTITY::GET_ENTITY_MODEL", "h->u64", v) or ""] then return end
	if st.bike ~= nil or rig.live then -- in a wheelie: the front wheel comes down first
		st.on, tour_wait = false, 2.5
		return
	end
	local r, f, u = axes(v)
	local speed = ask("number", "ENTITY::GET_ENTITY_SPEED", "h->f32", v) or 0
	if r == nil or speed < (if slow then 0.5 else TOUR.speed) or u[3] < 0.8 then return end
	-- the middle of the front wheel, seen from the bike
	local x, y, z
	local i = ask("number", "ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", v, vise.joaat("wheel_lf"))
	if i ~= nil and i >= 0 then
		x, y, z = ask("number", "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", v, i)
	end
	local ox, oy, oz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, 0.0, 0.0, 0.0)
	if ox == nil then return end
	if x == nil then
		i = nil
		log("no front wheel bone")
		x, y, z = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, 0.0, 0.72, -0.2)
	end
	local d = { x - ox, y - oy, z - oz }
	local floor = ground(x, y, z + 0.5)
	if floor == nil or z - floor > 0.9 then return end -- in the air
	local h = math.atan2(-f[1], f[2])
	local fx, fy = -math.sin(h), math.cos(h)
	-- room for the slide and for the bike to go round
	local far = math.max(0, speed * speed - TOUR.slide ^ 2) / (2 * TOUR.brake) + TOUR.turn * TOUR.slide
	local free = not blocked(v, { x, y, z + 0.4 }, { x + fx * (far + 1.9), y + fy * (far + 1.9), z + 0.4 + math.clamp(f[3], -0.3, 0.3) * far }, THINGS)
	for _, at in { far * 0.6, far } do
		local cx, cy = x + fx * at, y + fy * at
		local cz = (ground(cx, cy, z + 1) or floor) + 0.75
		for n = 0, 7 do
			local a = n * math.pi / 4
			free = free and not blocked(v, { cx, cy, cz }, { cx + math.cos(a) * 1.9, cy + math.sin(a) * 1.9, cz }, THINGS)
		end
	end
	if not free then
		log("360 refused: no room")
		return
	end
	steady(p, true)
	tour = { p = p, v = v, t = 0, k = 0, bone = i, sink = 0, h = h, speed = speed, way = if steering() > 0.3 then 1 else -1,
		wheel = { dot(d, r), dot(d, f), dot(d, u) }, size = math.clamp(z - floor, 0.2, 0.5), at = { x, y, z }, slope = math.asin(math.clamp(f[3], -0.5, 0.5)) }
end
local function tour_ride(p, dt)
	local m = tour
	if p ~= m.p or my_bike(p) ~= m.v or ask("boolean", "ENTITY::IS_ENTITY_DEAD", "h->b", p) == true then
		tour_end(p)
		return
	end
	local r, f, u = axes(m.v)
	local ox, oy, oz = ask("number", "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", m.v, 0.0, 0.0, 0.0)
	if r == nil or ox == nil then tour_end(p) return end
	local arm = add(add(add({ 0, 0, 0 }, r, m.wheel[1]), f, m.wheel[2]), u, m.wheel[3]) -- from the bike to its front wheel
	local wheel = add({ ox, oy, oz }, arm)
	if len(add(m.at, wheel, -1)) > 0.9 or u[3] < 0.1 or m.t > 7 then -- it hit something: back to the game
		log("360 stopped")
		tour_end(p)
		return
	end
	dt *= flip_slow
	m.t += dt
	if m.k > 0.8 and not braking() then
		m.speed = math.min(m.speed + 9 * dt, TOUR.away)
	else
		m.speed = math.max(m.speed - TOUR.brake * dt, math.min(m.speed, TOUR.slide))
	end
	if m.t > TOUR.up * 0.6 and m.speed < 6 then
		m.k = math.min(1, m.k + dt / TOUR.turn)
	end
	local up = smooth(m.t / TOUR.up) * (1 - smooth((m.k - 0.7) / 0.3))
	local h = m.h + m.way * 2 * math.pi * smooth(m.k)
	local before = m.at
	local x, y = before[1] - math.sin(m.h) * m.speed * dt, before[2] + math.cos(m.h) * m.speed * dt
	local floor = ground(x, y, wheel[3] + 0.5)
	-- the fork moves while the bike turns: the height the wheel really has is measured, and it is kept on the road
	if m.bone and floor and m.k > 0 then
		local _, _, bz = ask("number", "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", m.v, m.bone)
		if bz ~= nil then
			m.sink = math.clamp(m.sink + (floor + m.size - 0.02 * up - bz) * (1 - math.exp(-12 * dt)), -0.15, 0.1)
		end
	end
	m.at = { x, y, if floor then floor + m.size + m.sink * smooth((1 - m.k) / 0.1) else before[3] }
	local fx, fy = -math.sin(h), math.cos(h)
	local rear = ground(x - fx * 1.4, y - fy * 1.4, wheel[3] + 0.5)
	if floor and rear and math.abs(floor - rear) < 0.7 then
		m.slope += (math.atan2(floor - rear, 1.4) - m.slope) * (1 - math.exp(-10 * dt))
	end
	local a, b = m.slope - math.rad(TOUR.angle) * up, math.rad(-m.way * TOUR.lean) * math.sin(math.pi * m.k)
	local side, tall = { fy, -fx, 0 }, { -fx * math.sin(a), -fy * math.sin(a), math.cos(a) }
	local to = {
		add(add({ 0, 0, 0 }, side, math.cos(b)), tall, -math.sin(b)),
		{ fx * math.cos(a), fy * math.cos(a), math.sin(a) },
		add(add({ 0, 0, 0 }, tall, math.cos(b)), side, math.sin(b)),
	}
	-- the turn wanted during this frame, and what is still missing from the last ones
	local real = dt / flip_slow
	local gain = math.min(14, 0.6 / real)
	local spin = { 0, 0, 0 }
	for n, now in { r, f, u } do
		spin = add(spin, cross(now, to[n]), 0.5 * gain)
	end
	m.turned = { 0, 0, 0 }
	if m.to then
		for n = 1, 3 do m.turned = add(m.turned, cross(m.to[n], to[n]), 0.5 / real) end
	end
	spin = add(spin, m.turned)
	m.to = to
	local fast = len(spin)
	if fast > 9 then spin = add({ 0, 0, 0 }, spin, 9 / fast) end
	if m.k > 0 then -- the front tyre holds the turn back: from here the bike is put in place at every frame, and its speed matches
		arm = add(add(add({ 0, 0, 0 }, to[1], m.wheel[1]), to[2], m.wheel[2]), to[3], m.wheel[3])
		local put = add(m.at, arm, -1)
		call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", m.v, put[1], put[2], put[3], false, false, false, 0.0)
		call("ENTITY::SET_ENTITY_ROTATION", "h,v3,i32,b->", m.v, a, b, h, 2, true)
		wheel, spin = before, add({ 0, 0, 0 }, m.turned or { 0, 0, 0 })
	end
	local go = add(add({ 0, 0, 0 }, add(m.at, before, -1), 1 / real), add(before, wheel, -1), gain)
	go = add(go, cross(spin, arm), -1) -- the bike swings around its front wheel
	call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", m.v, go[1], go[2], go[3])
	call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", m.v, spin[1], spin[2], spin[3])
	if m.k >= 1 then
		call("ENTITY::SET_ENTITY_VELOCITY", "h,v3->", m.v, fx * m.speed, fy * m.speed, math.min(go[3], 0))
		call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY", "h,v3->", m.v, 0.0, 0.0, 0.0)
		tour_end(p)
	end
end
local held = {}
local function fresh(name, now)
	local was = held[name]
	held[name] = now
	return now and not was
end
local function key(name)
	local ok, d = pcall(vise.input.is_down, name)
	return ok and d == true
end
local function pad(name)
	local ok, d = pcall(vise.input.pad_is_down, name)
	return ok and d == true
end

local press, long = nil, false

vise.on_tick(function(dt)
	dt = math.clamp(dt, 0.001, 0.1)
	clock += dt
	local p = ask("string", "PLAYER::PLAYER_PED_ID", "->h")
	if not valid(p) then
		return
	end
	-- brake and exit together: over the bars, instead of the game's own way off the bike
	local ridden = if flip == nil then my_bike(p) else nil
	local brake = ridden ~= nil and braking() and (st.bike ~= nil or (ask("number", "ENTITY::GET_ENTITY_SPEED", "h->f32", ridden) or 0) >= FLIP_SPEED)
	if brake or flip or flip_wait then
		call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat("INPUT_VEH_EXIT"), false)
	end
	local over = fresh("flip", key(KEY_FLIP) or pad(PAD_FLIP)) and brake
	local round = fresh("round", key(KEY_SWERVE)) and brake
	-- on the pad it is brake and right: left alone also opens the radio of the game
	if fresh("round pad", pad("DPAD_RIGHT") and brake) and not long and tour == nil then
		round, press, long = true, 0.0, true -- this press is used up: it does not raise or lower the front wheel as well
	end
	if tour then
		local fine, bad = pcall(tour_ride, p, dt)
		if not fine then
			log("360 fault: " .. tostring(bad))
			tour_end(p)
		end
		return
	end
	if flip then
		local fine, bad = pcall(flip_ride, p, dt)
		if not fine then
			log("flip fault: " .. tostring(bad))
			flip_end()
		end
		return
	end
	if flip_wait then
		flip_wait -= dt
		if st.bike == nil and not rig.live then
			flip_wait = nil
			flip_start(p, true)
		elseif flip_wait <= 0 or st.on then
			flip_wait = nil
		end
	elseif tour_wait then
		tour_wait -= dt
		if st.bike == nil and not rig.live then
			tour_wait = nil
			tour_start(p, true)
		elseif tour_wait <= 0 or st.on then
			tour_wait = nil
		end
	elseif over then
		flip_start(p)
	elseif round then
		tour_start(p)
	end
	if fresh("up", key(KEY_UP)) then
		toggle(p)
	end
	if fresh("trick", key(KEY_TRICK)) then
		next_trick()
	end
	-- one button on the pad: a tap goes up or on to the next trick, a long press comes down
	if pad("DPAD_RIGHT") then
		press = (press or 0.0) + dt
		if press >= 0.45 and not long then
			long = true
			if st.on then
				toggle(p)
			end
		end
	elseif press ~= nil then
		if not long then
			if st.on then
				next_trick()
			else
				toggle(p)
			end
		end
		press, long = nil, false
	end
	local ok, why = pcall(ride, p, dt, key(KEY_SWERVE) or pad(PAD_SWERVE))
	if not ok then
		log("fault: " .. tostring(why))
		finish("fault", p)
	end
	clothes(p, st.on or rig.live, dt)
end)

log(MOD .. " " .. VERSION .. " loaded")
pcall(vise.storage.set, "version", VERSION)

vise.on_unload(function()
	pcall(flip_end)
	pcall(tour_end)
	pcall(gears_back, st.bike)
	if st.bike ~= nil and valid(st.rider) then
		pcall(steady, st.rider, false)
	end
	pcall(vise.anim.pose.clear_all)
	pcall(redress)
end)
