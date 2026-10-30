extends Node
## Estado global de la partida (autoload "GameState").
## Etapa 2: carga los datos, guarda el estado y avanza turnos (1 -> 48).
## Las formulas entre estadisticas llegan en la Etapa 3 (ver sim/motor.py).

signal turno_cambiado(turno: int)
signal estado_cambiado
signal mandato_terminado

const RUTA_DATOS := "res://data/"
const MESES := ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio",
	"Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"]

# --- Datos de configuracion (solo lectura, vienen de /data) ---
var def_stats: Dictionary = {}   # id -> definicion (nombre, unidad, umbrales...)
var def_cartas: Dictionary = {}  # id -> carta
var def_bloques: Array = []      # bloques iniciales
var reglas: Dictionary = {}

# --- Estado de la partida ---
var turno: int = 1
var turnos_totales: int = 48
var stats: Dictionary = {}           # id -> valor actual
var bloques: Array = []              # copia mutable de los bloques
var leyes_vigentes: Dictionary = {}  # id_carta -> {"turno": int, "dnu": bool}
var cola_efectos: Array = []         # efectos diferidos (Etapa 4)
var capital_politico: int = 0
var mano: Array = []                 # ids de cartas en mano
var semilla: int = 0
var rng := RandomNumberGenerator.new()
var terminado: bool = false


func _ready() -> void:
	_cargar_datos()
	nuevo_mandato()


func _cargar_datos() -> void:
	def_stats = _leer_json("stats.json").get("stats", {})
	reglas = _leer_json("rules.json")
	def_bloques = _leer_json("blocks.json").get("bloques", [])
	def_cartas.clear()
	for c in _leer_json("cards.json").get("cartas", []):
		def_cartas[c["id"]] = c
	turnos_totales = int(reglas.get("mandato", {}).get("turnos", 48))


func _leer_json(nombre: String) -> Dictionary:
	var ruta := RUTA_DATOS + nombre
	var texto := FileAccess.get_file_as_string(ruta)
	if texto.is_empty():
		push_error("GameState: no se pudo leer %s" % ruta)
		return {}
	var datos = JSON.parse_string(texto)
	if typeof(datos) != TYPE_DICTIONARY:
		push_error("GameState: JSON invalido en %s" % ruta)
		return {}
	return datos


func nuevo_mandato(nueva_semilla: int = -1) -> void:
	semilla = nueva_semilla if nueva_semilla >= 0 else randi()
	rng.seed = semilla
	turno = 1
	terminado = false
	stats.clear()
	for id in def_stats:
		stats[id] = float(def_stats[id]["inicial"])
	bloques = def_bloques.duplicate(true)
	leyes_vigentes.clear()
	cola_efectos.clear()
	capital_politico = int(reglas.get("capital_politico", {}).get("inicial", 8))
	_repartir_mano()
	turno_cambiado.emit(turno)
	estado_cambiado.emit()


## Boton "Finalizar turno". En la Etapa 3 aca se corre la maquina de fases.
func avanzar_turno() -> void:
	if terminado:
		return
	if turno >= turnos_totales:
		terminado = true
		mandato_terminado.emit()
		return
	turno += 1
	_repartir_mano()
	turno_cambiado.emit(turno)
	estado_cambiado.emit()


## Placeholder de la Etapa 2: 3 cartas al azar (con la semilla) que no esten vigentes.
## La regla "2 del mazo + 1 contextual" llega en la Etapa 4.
func _repartir_mano() -> void:
	var disponibles: Array = []
	for id in def_cartas:
		if not leyes_vigentes.has(id):
			disponibles.append(id)
	mano.clear()
	for i in mini(3, disponibles.size()):
		var idx := rng.randi_range(0, disponibles.size() - 1)
		mano.append(disponibles[idx])
		disponibles.remove_at(idx)


# ------------------------------------------------------------------ consultas

## "TURNO 23 / 48 — Octubre, Año 2". Turno 1 = diciembre del año 1.
func fecha_texto(t: int = turno) -> String:
	var mes := (11 + (t - 1)) % 12
	var anio := int((t - 1) / 12.0) + 1
	return "TURNO %d / %d — %s, Año %d" % [t, turnos_totales, MESES[mes], anio]


## "estable" | "riesgo" | "crisis" segun los umbrales de stats.json.
func nivel(id: String) -> String:
	var d: Dictionary = def_stats[id]
	var v: float = stats[id]
	if d["mejor_alto"]:
		if v < d["crisis"]: return "crisis"
		if v < d["riesgo"]: return "riesgo"
		return "estable"
	if v >= d["crisis"]: return "crisis"
	if v >= d["riesgo"]: return "riesgo"
	return "estable"


## "favor" | "neutral" | "contra" segun la relacion del bloque.
func estado_bloque(b: Dictionary) -> String:
	var c: Dictionary = reglas.get("congreso", {})
	if b["relacion"] >= c.get("umbral_a_favor", 65): return "favor"
	if b["relacion"] < c.get("umbral_en_contra", 35): return "contra"
	return "neutral"


func stats_visibles() -> Array:
	var out: Array = []
	for id in def_stats:
		if def_stats[id].get("visible", false):
			out.append(id)
	return out
