class_name Economia
extends RefCounted
## Fase de ACTUALIZACION (fin de mes): relaciones entre estadisticas.
## Es un port 1:1 de sim/motor.py -> fin_de_turno() (pasos 1, 3-7, 10 y 11).
## Si cambias una formula aca, cambiala tambien en el simulador y regenera
## tests/referencia_etapa3.json (python sim/referencia_etapa3.py).
## Todavia NO incluye: eventos (Etapa 7), crisis/derrotas (Etapa 8), Congreso (Etapa 5).

const SERVICIOS := ["educacion", "salud", "seguridad"]


## Corre el fin de mes sobre el GameState `gs`. Devuelve noticias explicando lo que paso.
static func fin_de_mes(gs: Node) -> Array[String]:
	var noticias: Array[String] = []
	var t: int = gs.turno
	var s: Dictionary = gs.stats
	var r: Dictionary = gs.reglas
	var f: Dictionary = r["fiscal"]
	var inf: Dictionary = r["inflacion"]
	var pop: Dictionary = r["popularidad"]

	# 1. efectos programados (cartas: Etapa 4)
	var nueva_cola: Array = []
	for e in gs.cola_efectos:
		if e.get("ley", "") != "" and not gs.leyes_vigentes.has(e["ley"]):
			continue
		if e["desde"] <= t:
			gs.aplicar_efecto(e["stat"], e["valor"])
		if e.get("hasta", -1) == -1 or e["hasta"] > t:
			nueva_cola.append(e)
	gs.cola_efectos = nueva_cola

	# 3. fiscal y emision
	var recaud: float = f["recaudacion_base"] * (1 - (s["desempleo"] - 7.5) * f["recaudacion_por_desempleo"])
	recaud *= 1 - s["inflacion"] / 100 * f["erosion_inflacion"]
	var resultado: float = recaud - f["gasto_base"]
	s["dinero"] += resultado
	var emit: float = gs.emision_turno
	gs.emision_turno = 0.0
	if s["dinero"] < 0:
		emit += -s["dinero"]
		s["dinero"] = 0.0
	gs.emision.pop_front()
	gs.emision.append(emit)
	if emit > 0:
		noticias.append("No alcanzó la caja: el Tesoro emitió $%.1f para cubrir el déficit. Eso empuja la inflación." % emit)
	elif resultado < 0:
		noticias.append("Resultado fiscal del mes: %.1f. La caja se achica." % resultado)
	else:
		noticias.append("Resultado fiscal del mes: +%.1f." % resultado)

	# 4. inflacion
	var suma_emision: float = 0.0
	for x in gs.emision:
		suma_emision += x
	var meta: float = (inf["piso"] + inf["coef_emision"] * suma_emision / gs.emision.size()
		+ inf["espiral"] * maxf(0, s["inflacion"] - inf["umbral_espiral"]))
	s["inflacion"] += (meta - s["inflacion"]) * inf["inercia"]

	# 5. desempleo y pobreza
	var d: Dictionary = r["desempleo"]
	var obj_d: float = d["base"] + d["peso_inflacion"] * maxf(0, s["inflacion"] - d["umbral_inflacion"])
	s["desempleo"] += (obj_d - s["desempleo"]) * d["velocidad"]
	var p: Dictionary = r["pobreza"]
	var obj_p: float = (p["base"] + p["peso_desempleo"] * (s["desempleo"] - p["ref_desempleo"])
		+ p["peso_inflacion"] * (s["inflacion"] - p["ref_inflacion"]))
	s["pobreza"] += (obj_p - s["pobreza"]) * p["velocidad"]

	# 6. servicios, reservas y corrupcion
	for k in SERVICIOS:
		s[k] -= r["servicios"]["decaimiento"]
	s["reservas"] -= r["reservas"]["drenaje_por_turno"]
	var venc = r["reservas"]["vencimientos"].get(str(t))
	if venc != null:
		s["reservas"] -= venc
		noticias.append("Se pagó un vencimiento de deuda: las reservas bajan %s." % str(venc))
	s["corrupcion"] -= r["corrupcion"]["decaimiento"]

	# 7. popularidad
	var serv: float = 0.0
	for k in SERVICIOS:
		serv += s[k]
	serv = serv / 3
	var obj: float = (pop["base"] - pop["peso_inflacion"] * (s["inflacion"] - pop["ref_inflacion"])
		- pop["peso_desempleo"] * (s["desempleo"] - pop["ref_desempleo"])
		- pop["peso_pobreza"] * (s["pobreza"] - pop["ref_pobreza"])
		+ pop["peso_servicios"] * (serv - pop["ref_servicios"]) + gs.luna_de_miel)
	var habia_luna: bool = gs.luna_de_miel > 0
	gs.luna_de_miel = maxf(0, gs.luna_de_miel - pop["luna_de_miel_decae"])
	if habia_luna and gs.luna_de_miel <= 0:
		noticias.append("Se terminó la luna de miel: la gente ahora juzga solo los resultados.")
	s["popularidad"] += (obj - s["popularidad"]) * pop["velocidad"]

	# 10. limites
	for id in gs.def_stats:
		var def: Dictionary = gs.def_stats[id]
		s[id] = clampf(s[id], def["min"], def["max"])

	# 11. capital politico
	var cp: Dictionary = r["capital_politico"]
	var regen: int = int(cp["regen_base"]) + int(floor(s["popularidad"] / cp["regen_por_popularidad"]))
	gs.capital_politico = clampi(gs.capital_politico + regen, 0, int(cp["maximo"]))

	return noticias
