extends Control
## Pantalla principal (Etapa 2): solo muestra GameState y avanza turnos.
## Todo es placeholder: paneles, labels con la fuente por defecto y barras.

const COLOR_NIVEL := {
	"estable": Color("#2ecc71"),
	"riesgo": Color("#f1c40f"),
	"crisis": Color("#e74c3c"),
}
const COLOR_ESTADO_BLOQUE := {
	"favor": Color("#2ecc71"),
	"neutral": Color("#bdc3c7"),
	"contra": Color("#e74c3c"),
}
const TEXTO_ESTADO_BLOQUE := {"favor": "A favor", "neutral": "Neutral", "contra": "En contra"}
const COLOR_CATEGORIA := {
	"economia": Color("#2980b9"),
	"social": Color("#e67e22"),
	"salud": Color("#16a085"),
	"educacion": Color("#8e44ad"),
	"seguridad": Color("#34495e"),
	"infraestructura": Color("#7f8c8d"),
	"institucional": Color("#c0392b"),
}
const TEXTO_MAYORIA := {"simple": "Mayoría simple", "absoluta": "Mayoría absoluta", "especial": "Mayoría 2/3"}

@onready var label_turno: Label = %LabelTurno
@onready var label_semilla: Label = %LabelSemilla
@onready var label_capital: Label = %LabelCapital
@onready var lista_stats: VBoxContainer = %ListaStats
@onready var label_noticias: Label = %LabelNoticias
@onready var contenedor_cartas: HBoxContainer = %Cartas
@onready var label_totales: Label = %LabelTotales
@onready var lista_bloques: VBoxContainer = %ListaBloques
@onready var boton_finalizar: Button = %BotonFinalizar
@onready var pantalla_fin: PanelContainer = %PantallaFin
@onready var boton_nuevo: Button = %BotonNuevo
@onready var label_estado: Label = $Margen/Columnas/BarraInferior/LabelEstado
@onready var label_detalle_fin: Label = $PantallaFin/Caja/LabelDetalle

var filas_stats: Dictionary = {}  # id -> {"valor": Label, "delta": Label, "barra": ProgressBar}


func _ready() -> void:
	_crear_filas_stats()
	boton_finalizar.pressed.connect(_on_finalizar)
	boton_nuevo.pressed.connect(_on_nuevo)
	GameState.estado_cambiado.connect(_refrescar)
	GameState.mandato_terminado.connect(_on_mandato_terminado)
	_refrescar()


func _unhandled_input(event: InputEvent) -> void:
	# Atajo de prueba: barra espaciadora = Finalizar turno
	if event.is_action_pressed("ui_accept") and not pantalla_fin.visible:
		_on_finalizar()


func _crear_filas_stats() -> void:
	for id in GameState.stats_visibles():
		var d: Dictionary = GameState.def_stats[id]
		var fila := VBoxContainer.new()
		var cabecera := HBoxContainer.new()
		var nombre := Label.new()
		nombre.text = d["nombre"]
		nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var valor := Label.new()
		var delta := Label.new()
		delta.custom_minimum_size = Vector2(56, 0)
		delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cabecera.add_child(nombre)
		cabecera.add_child(valor)
		cabecera.add_child(delta)
		var barra := ProgressBar.new()
		barra.min_value = d["min"]
		barra.max_value = d["max"]
		barra.show_percentage = false
		barra.custom_minimum_size = Vector2(0, 14)
		fila.add_child(cabecera)
		fila.add_child(barra)
		lista_stats.add_child(fila)
		filas_stats[id] = {"valor": valor, "delta": delta, "barra": barra}


func _refrescar() -> void:
	label_turno.text = GameState.fecha_texto()
	label_semilla.text = "Semilla: %d" % GameState.semilla
	label_capital.text = "Capital político: %d" % GameState.capital_politico
	boton_finalizar.text = "Finalizar mandato ■" if GameState.turno >= GameState.turnos_totales else "Finalizar turno ▶"
	_refrescar_stats()
	_refrescar_cartas()
	_refrescar_congreso()
	label_noticias.text = _texto_noticias()
	label_estado.text = _texto_estado()


func _refrescar_stats() -> void:
	for id in filas_stats:
		var d: Dictionary = GameState.def_stats[id]
		var v: float = GameState.stats[id]
		var fila: Dictionary = filas_stats[id]
		fila["valor"].text = "%s %s" % [_formatear(v), d["unidad"]]
		fila["barra"].value = v
		fila["barra"].modulate = COLOR_NIVEL[GameState.nivel(id)]
		_mostrar_variacion(fila["delta"], id, GameState.variacion.get(id, 0.0))


## Muestra cuanto cambio la stat el ultimo mes: verde si mejoro, rojo si empeoro.
func _mostrar_variacion(label: Label, id: String, dv: float) -> void:
	if absf(dv) < 0.05:
		label.text = "="
		label.modulate = Color(1, 1, 1, 0.4)
		return
	label.text = "%+.1f" % dv
	var mejora: bool = (dv > 0) == bool(GameState.def_stats[id]["mejor_alto"])
	label.modulate = COLOR_NIVEL["estable"] if mejora else COLOR_NIVEL["crisis"]


func _formatear(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


func _refrescar_cartas() -> void:
	for hijo in contenedor_cartas.get_children():
		hijo.queue_free()
	for id in GameState.mano:
		contenedor_cartas.add_child(_crear_carta(GameState.def_cartas[id]))


## Placeholder de carta: caja con color de categoria, nombre, descripcion y etiquetas.
func _crear_carta(c: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(220, 300)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = COLOR_CATEGORIA.get(c.get("categoria", ""), Color.DIM_GRAY).darkened(0.35)
	estilo.border_color = COLOR_CATEGORIA.get(c.get("categoria", ""), Color.DIM_GRAY)
	estilo.set_border_width_all(3)
	estilo.set_corner_radius_all(8)
	estilo.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", estilo)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	panel.add_child(caja)

	var categoria := Label.new()
	categoria.text = String(c.get("categoria", "")).to_upper()
	categoria.modulate = Color(1, 1, 1, 0.7)
	caja.add_child(categoria)

	var nombre := Label.new()
	nombre.text = c["nombre"]
	nombre.add_theme_font_size_override("font_size", 18)
	nombre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caja.add_child(nombre)

	var desc := Label.new()
	desc.text = c.get("descripcion", "")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	caja.add_child(desc)

	var etiquetas := Label.new()
	var dnu := "DNU: sí" if c.get("decretable", false) else "DNU: no"
	etiquetas.text = "%s · %s" % [TEXTO_MAYORIA.get(c.get("mayoria", ""), "?"), dnu]
	etiquetas.modulate = Color(1, 1, 1, 0.8)
	caja.add_child(etiquetas)
	return panel


func _refrescar_congreso() -> void:
	for hijo in lista_bloques.get_children():
		hijo.queue_free()
	var favor_d := 0
	var favor_s := 0
	for b in GameState.bloques:
		var estado := GameState.estado_bloque(b)
		if estado == "favor":
			favor_d += int(b["diputados"])
			favor_s += int(b["senadores"])
		var fila := HBoxContainer.new()
		var muestra := ColorRect.new()
		muestra.color = Color(b["color"])
		muestra.custom_minimum_size = Vector2(12, 12)
		muestra.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nombre := Label.new()
		nombre.text = b["nombre"]
		nombre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nombre.clip_text = true
		var bancas := Label.new()
		bancas.text = "%d / %d" % [int(b["diputados"]), int(b["senadores"])]
		var etiqueta := Label.new()
		etiqueta.text = TEXTO_ESTADO_BLOQUE[estado]
		etiqueta.custom_minimum_size = Vector2(80, 0)
		etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		etiqueta.modulate = COLOR_ESTADO_BLOQUE[estado]
		for n in [muestra, nombre, bancas, etiqueta]:
			fila.add_child(n)
		lista_bloques.add_child(fila)
	label_totales.text = "A favor: %d/257 diputados · %d/72 senadores" % [favor_d, favor_s]


func _texto_noticias() -> String:
	var lineas: Array[String] = []
	var t := GameState.turno
	var r: Dictionary = GameState.reglas["mandato"]
	if t == int(r["elecciones_turno"]):
		lineas.append("Este mes hay elecciones legislativas de medio término.")
	elif t == int(r["asuncion_congreso_turno"]):
		lineas.append("Asume la nueva composición del Congreso.")
	elif t == GameState.turnos_totales and not GameState.terminado:
		lineas.append("Último mes de mandato.")
	for n in GameState.noticias:
		lineas.append(n)
	return "• " + "\n• ".join(lineas)


func _texto_estado() -> String:
	var em := 0.0
	for x in GameState.emision:
		em += x
	var partes: Array[String] = ["Fase: %s" % GameState.NOMBRE_FASE[GameState.fase]]
	if GameState.luna_de_miel > 0:
		partes.append("Luna de miel: %d meses" % int(GameState.luna_de_miel))
	partes.append("Emisión últimos %d meses: $%.1f" % [GameState.emision.size(), em])
	return "   ·   ".join(partes)


func _on_finalizar() -> void:
	GameState.avanzar_turno()


func _on_mandato_terminado() -> void:
	var lineas: Array[String] = ["Nota provisoria: %.1f / 10" % GameState.nota(), ""]
	for id in GameState.stats_visibles():
		var d: Dictionary = GameState.def_stats[id]
		lineas.append("%s: %s %s" % [d["nombre"], _formatear(GameState.stats[id]), d["unidad"]])
	label_detalle_fin.text = "\n".join(lineas)
	pantalla_fin.visible = true
	boton_finalizar.disabled = true


func _on_nuevo() -> void:
	pantalla_fin.visible = false
	boton_finalizar.disabled = false
	GameState.nuevo_mandato()
