extends Node
## Estado global de la partida (autoload "GameState").
## Etapa 3: maquina de fases del turno + fin de mes con las formulas (ver Economia).

signal turno_cambiado(turno: int)
signal fase_cambiada(fase: Fase)
signal estado_cambiado
signal mandato_terminado

## Fases del turno (contexto-juego.md §4). En la Etapa 3 solo PLANIFICACION espera
## al jugador; el resto se corre de corrido al tocar "Finalizar turno".
enum Fase { INICIO, PLANIFICACION, VOTACION, EFECTOS, OPOSICION, EVENTOS, ACTUALIZACION, FIN_MANDATO }
const NOMBRE_FASE := {
	Fase.INICIO: "Inicio del mes",
	Fase.PLANIFICACION: "Planificación",
	Fase.VOTACION: "Votación",
	Fase.EFECTOS: "Efectos",
	Fase.OPOSICION: "Iniciativas de la oposición",
	Fase.EVENTOS: "Eventos",
	Fase.ACTUALIZACION: "Actualización",
	Fase.FIN_MANDATO: "Fin del mandato",
}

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
var fase: Fase = Fase.INICIO
var stats: Dictionary = {}           # id -> valor actual
var stats_previos: Dictionary = {}   # valores al empezar el mes
var variacion: Dictionary = {}       # cuanto cambio cada stat en el ultimo mes cerrado
var bloques: Array = []              # copia mutable de los bloques
var leyes_vigentes: Dictionary = {}  # id_carta -> {"turno": int, "dnu": bool}
var cola_efectos: Array = []         # {stat, valor, desde, hasta(-1 = mientras la ley siga), ley}
var capital_politico: int = 0
var mano: Array = []                 # ids de cartas en mano
var noticias: Array[String] = []     # lo que paso en el ultimo fin de mes
var historial: Array = []            # un Dictionary de stats por turno cerrado
var semilla: int = 0
var rng := RandomNumberGenerator.new()
var terminado: bool = false

# --- Economia ---
var emision: Array = []      # emision de los ultimos N meses (ventana de la inflacion)
var emision_turno: float = 0.0
var luna_de_miel: float = 0.0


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
	stats_previos = stats.duplicate()
	variacion.clear()
	bloques = def_bloques.duplicate(true)
	leyes_vigentes.clear()
	cola_efectos.clear()
	historial.clear()
	capital_politico = int(reglas["capital_politico"]["inicial"])
	emision.clear()
	for i in int(reglas["inflacion"]["ventana_emision"]):
		emision.append(0.0)
	emision_turno = 0.0
	luna_de_miel = float(reglas["popularidad"]["luna_de_miel_inicial"])
	noticias = ["Asume el nuevo gobierno. Hereda déficit, inflación y pobreza en zona de riesgo."]
	_iniciar_mes()
	turno_cambiado.emit(turno)


# ------------------------------------------------------------------ fases

func _cambiar_fase(nueva: Fase) -> void:
	fase = nueva
	fase_cambiada.emit(fase)


## INICIO -> PLANIFICACION: reparte la mano y espera al jugador.
func _iniciar_mes() -> void:
	_cambiar_fase(Fase.INICIO)
	stats_previos = stats.duplicate()
	_repartir_mano()
	_cambiar_fase(Fase.PLANIFICACION)
	estado_cambiado.emit()


## Boton "Finalizar turno": corre las fases que siguen a la planificacion y abre el mes siguiente.
func avanzar_turno() -> void:
	if terminado or fase != Fase.PLANIFICACION:
		return
	_cambiar_fase(Fase.VOTACION)       # Etapa 5: votacion de la carta elegida
	_cambiar_fase(Fase.EFECTOS)        # Etapa 4: efectos inmediatos de la carta
	_cambiar_fase(Fase.OPOSICION)      # Etapa 8: leyes de la oposicion y veto
	_cambiar_fase(Fase.EVENTOS)        # Etapa 7: eventos
	_cambiar_fase(Fase.ACTUALIZACION)
	noticias = Economia.fin_de_mes(self)
	for id in stats:
		variacion[id] = stats[id] - stats_previos[id]
	historial.append(stats.duplicate())
	if turno >= turnos_totales:
		terminado = true
		_cambiar_fase(Fase.FIN_MANDATO)
		estado_cambiado.emit()
		mandato_terminado.emit()
		return
	turno += 1
	_agregar_avisos_de_nivel()
	_iniciar_mes()
	turno_cambiado.emit(turno)


## Suma una noticia cada vez que una estadistica visible cambia de nivel (estable/riesgo/crisis).
func _agregar_avisos_de_nivel() -> void:
	var orden := {"estable": 0, "riesgo": 1, "crisis": 2}
	for id in stats_visibles():
		var antes := _nivel_de(id, stats_previos[id])
		var ahora := nivel(id)
		if antes == ahora:
			continue
		var nombre: String = def_stats[id]["nombre"]
		if orden[ahora] > orden[antes]:
			noticias.append("ALERTA: %s pasó a %s." % [nombre, ahora.to_upper()])
		else:
			noticias.append("%s mejoró: ahora está %s." % [nombre, ahora])


## Placeholder: 3 cartas al azar (con la semilla) que no esten vigentes.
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


## Aplica un efecto a una estadistica (lo usan las cartas y la cola de efectos).
## "emision" es especial: suma a la emision del mes. Las mejoras de servicios rinden menos con corrupcion.
func aplicar_efecto(stat: String, valor: float) -> void:
	if stat == "emision":
		emision_turno += valor
		return
	if stat in Economia.SERVICIOS and valor > 0:
		valor *= 1 - stats["corrupcion"] / reglas["servicios"]["eficacia_corrupcion"]
	stats[stat] += valor


# ------------------------------------------------------------------ consultas

## "TURNO 23 / 48 — Octubre, Año 2". Turno 1 = diciembre del año 1.
func fecha_texto(t: int = turno) -> String:
	var mes := (11 + (t - 1)) % 12
	var anio := int((t - 1) / 12.0) + 1
	return "TURNO %d / %d — %s, Año %d" % [t, turnos_totales, MESES[mes], anio]


## "estable" | "riesgo" | "crisis" segun los umbrales de stats.json.
func nivel(id: String) -> String:
	return _nivel_de(id, stats[id])


func _nivel_de(id: String, v: float) -> String:
	var d: Dictionary = def_stats[id]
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


## Nota provisoria 0-10 (contexto-juego.md §13, sin promesas todavia).
func nota() -> float:
	var total := 0.0
	var pesos: Dictionary = reglas["puntuacion"]["pesos"]
	for id in pesos:
		var w: Dictionary = pesos[id]
		var x: float = (stats[id] - w["peor"]) / (w["mejor"] - w["peor"])
		total += w["peso"] * clampf(x, 0, 1)
	return clampf(10 * total, 0, 10)
