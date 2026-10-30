extends Control
## Test de la Etapa 3: corre 48 meses sin jugar cartas y compara, turno por turno,
## cada estadistica contra la referencia del simulador de Python
## (tests/referencia_etapa3.json, generada por sim/referencia_etapa3.py).
## Uso: abrir tests/test_etapa3.tscn y apretar F6. Resultado en pantalla y en "Salida".

const TOLERANCIA := 1e-6


func _ready() -> void:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 22)
	label.position = Vector2(40, 40)
	add_child(label)
	var errores := correr()
	if errores.is_empty():
		label.text = "ETAPA 3: PASÓ\n48 turnos idénticos al simulador de Python."
		label.modulate = Color("#2ecc71")
		print("[test_etapa3] PASO: 48 turnos identicos a la referencia")
	else:
		label.text = "ETAPA 3: FALLÓ (%d diferencias)\n%s" % [errores.size(), "\n".join(errores.slice(0, 15))]
		label.modulate = Color("#e74c3c")
		for e in errores:
			printerr("[test_etapa3] ", e)


func correr() -> Array[String]:
	var errores: Array[String] = []
	var ref = JSON.parse_string(FileAccess.get_file_as_string("res://tests/referencia_etapa3.json"))
	if typeof(ref) != TYPE_DICTIONARY:
		errores.append("No se pudo leer tests/referencia_etapa3.json")
		return errores
	# Instancia propia de GameState (no toca el autoload del juego).
	var gs: Node = load("res://scripts/autoload/game_state.gd").new()
	gs._cargar_datos()
	gs.nuevo_mandato(0)
	for paso in ref["turnos"]:
		var t := int(paso["turno"])
		if gs.turno != t:
			errores.append("Turno esperado %d, GameState esta en %d" % [t, gs.turno])
			break
		gs.avanzar_turno()
		for id in paso["stats"]:
			var esperado: float = paso["stats"][id]
			var obtenido: float = gs.stats[id]
			if absf(esperado - obtenido) > TOLERANCIA:
				errores.append("Turno %d, %s: esperado %.6f, Godot %.6f" % [t, id, esperado, obtenido])
		if int(paso["capital_politico"]) != gs.capital_politico:
			errores.append("Turno %d, capital politico: esperado %d, Godot %d" % [t, int(paso["capital_politico"]), gs.capital_politico])
	if not gs.terminado:
		errores.append("Despues del turno 48 el mandato deberia estar terminado")
	gs.free()
	return errores
