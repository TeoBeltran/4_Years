# PRESIDENTE / DIPUTADOS — Contexto del juego
**Versión:** 2.2 (Etapas 0 a 3 hechas)
**Fecha:** octubre 2026
**Motor:** Godot 4.7 (GDScript). Proyecto en `4_Years/4-years/`, simulador en `4_Years/sim/`.
**Género:** estrategia política / gestión / cartas, ambientado en Argentina
**Plataforma objetivo:** PC (Steam)

Este documento separa todo en tres niveles:
- ✅ **DECIDIDO**: aprobado por el autor.
- 🟡 **RECOMENDADO**: propuesta aceptada en general, pero con detalles a confirmar. **Todo lo marcado "🟡 E0" es la propuesta de la Etapa 0, validada en la simulación de la Etapa 1, y espera la confirmación del autor.**
- ❓ **PENDIENTE**: no definido; hay que evaluarlo.

**Fuente de verdad de los números:** `4-years/data/*.json` (stats, cards, blocks, rules). Este documento explica las reglas; los valores exactos viven en los JSON.

---

## 1. Premisa
El jugador es presidente de Argentina durante 4 años. Cada mes toma decisiones (cartas y acciones políticas), administra el Estado, negocia con el Congreso y responde a eventos. Si termina el mandato, recibe un informe y una nota final. Si el país o el gobierno colapsan, la partida termina antes.

**Pitch:** "Gobierná Argentina durante cuatro años sin que el país, ni tu gobierno, se caigan."

**Diferencial frente a Democracy 4, Suzerain, Reigns y Frostpunk:** Argentina, con su humor y sus instituciones, y un Congreso bicameral como sistema jugable real.

## 2. Principios de diseño (✅)
1. Todo se juega desde la interfaz: sin mapas, sin personajes que se muevan y sin 3D.
2. Fácil de entender y difícil de dominar.
3. Ninguna carta es siempre la mejor: su valor depende del contexto.
4. Las consecuencias pueden ser inmediatas o diferidas.
5. Las estadísticas interactúan entre sí; no es "sumar y restar puntos".
6. El jugador siempre tiene que poder entender por qué pasó lo que pasó.
7. Primero los sistemas, después el contenido. Todo contenido es **dato configurable**, no código especial.
8. Hay realismo institucional cuando aporta, y simplificación cuando hace falta (y se señala cuando se simplifica).
9. Alcance indie: sistemas reutilizables.

## 3. Estructura del mandato (✅)
- **48 turnos = 48 meses.** 1 turno = 1 mes.
- El turno 1 es diciembre del año 1 (asunción el 10 de diciembre). El turno 48 es noviembre del año 4. El "año" es año de mandato (año 1 = dic a nov).
- La interfaz muestra, por ejemplo, `TURNO 23 / 48 — Octubre, Año 2`.
- **Hito programado:** las elecciones legislativas de medio término son en el **turno 23** (octubre, año 2). La nueva composición del Congreso asume en el **turno 25** (diciembre, año 2). Se renueva la mitad de Diputados y un tercio del Senado. La popularidad acumulada influye en el resultado (§7.6).

## 4. Ciclo de turno (🟡 estructura acordada, detalles a ajustar)
✅ Implementado en Godot (Etapa 3) como máquina de fases en `GameState`: INICIO → PLANIFICACIÓN (espera al jugador) → VOTACIÓN → EFECTOS → OPOSICIÓN → EVENTOS → ACTUALIZACIÓN → mes siguiente (o FIN DEL MANDATO). Por ahora solo ACTUALIZACIÓN hace algo: el resto son fases vacías que se llenan en las Etapas 4 a 8.

1. **Inicio:** fecha, estadísticas, noticias, riesgos y próximos eventos.
2. **Mano de cartas:** se muestran 3 cartas: 2 del mazo y 1 contextual. 🟡 E0: la contextual es una carta que mejora la estadística visible en peor estado. ❓ Posibilidad de guardar 1 carta para un turno posterior.
3. **Acciones políticas:** 🟡 E0: **hasta 2 acciones por turno** (§8).
4. **Elegir 1 carta (o pasar):** según su tipo, va al Congreso o se aplica por DNU.
5. **Votación:** se muestra la **probabilidad de aprobación antes de votar** y luego se resuelve.
6. **Efectos:** se aplican los inmediatos y se agendan los diferidos.
7. **Iniciativas de la oposición** (ocasionales; ver §9).
8. **Eventos** aleatorios, condicionados y programados.
9. **Actualización** (🟡 E0, en este orden): efectos diferidos → eventos → resultado fiscal y emisión → inflación → desempleo y pobreza → decaimiento de servicios, reservas y corrupción → popularidad → estados de crisis → relación con los bloques (deriva, coaliciones, revisión de DNU) → capital político → elecciones → derrotas.
10. Pasa al siguiente turno.

## 5. Estadísticas

### 5.1. Las 12 estadísticas originales (versión 1.0)
Popularidad, Dinero del Estado, Inflación, Educación, Seguridad, Salud pública, Desempleo, Corrupción, Reservas, PIB, Pobreza y Congreso.

### 5.2. Estadísticas definitivas (✅ lista; 🟡 E0 escalas y valores)
| Estadística | Visible | Escala | Inicial | Riesgo | Crisis |
|---|---|---|---|---|---|
| Popularidad | ✅ | 0–100 % | 55 | < 40 | < 25 |
| Dinero del Estado | ✅ | $ abstractos, 0–200 (recaudación mensual ≈ 10) | 30 | < 20 | < 5 |
| Inflación | ✅ | **% mensual** (la UI puede mostrar también el anual) | 4,5 | ≥ 3 | ≥ 8 |
| Educación | ✅ | 0–100 pts | 50 | < 45 | < 30 |
| Seguridad | ✅ | 0–100 pts | 45 | < 45 | < 30 |
| Salud pública | ✅ | 0–100 pts | 50 | < 45 | < 30 |
| Desempleo | ✅ | % (2–35) | 7,5 | ≥ 10 | ≥ 15 |
| Pobreza | ✅ | % (3–80) | 40 | ≥ 35 | ≥ 50 |
| Reservas | secundaria | USD MM abstractos, 0–100 | 22 | < 15 | < 5 |
| Corrupción | oculta | 0–100 | 30 | — | — |

El país arranca "heredado": inflación y pobreza ya en Riesgo, seguridad al borde.

**Inflación es simbólica (✅ decidido por el autor):** no encarece nada dentro del juego. Los costos de cartas, acciones y DNU, y los montos de Dinero del Estado, quedan siempre iguales sin importar la inflación. Es un indicador de cuánta inflación hubo, que pesa a través de sus relaciones con otras estadísticas (popularidad, pobreza, desempleo; §5.3), no a través de los precios.

**Reservas (✅ secundaria):** son las reservas del Banco Central, distintas del Dinero del Estado. Se usan con cartas especiales (fondo de obras con reservas) y se recuperan con otras (FMI, cepo, baja de retenciones). ❓ Si se ven siempre o solo en un panel de detalle.

**Corrupción (✅ oculta):** se percibe por sus efectos (escándalos, menor eficacia del gasto). Se revela en el informe final.

**Congreso (✅ oculto como barra):** se calcula a partir de los bloques (§7).

**Descartada (✅):** PIB.

**Capital político:** recurso del jugador (§8).

### 5.3. Relaciones entre estadísticas (🟡 E0, coeficientes en `rules.json`)
Todas las estadísticas "lentas" se mueven **una fracción del camino hacia un objetivo** cada turno, así nada salta de golpe y el jugador ve la tendencia.

- **Fiscal:** resultado mensual = recaudación − gasto base (11) + efectos de las leyes vigentes. Recaudación = 10 × (1 − 3% por cada punto de desempleo sobre 7,5) × (1 − 1,5 × inflación/100) — **efecto Olivera-Tanzi:** la inflación come recaudación. Hay un déficit heredado de ≈ 1 por mes.
- **Emisión:** si la caja queda negativa, la diferencia se **emite** y la caja vuelve a 0. Algunas cartas (adelantos del BCRA) suman emisión directa.
- **Inflación:** meta = 2,2 + 1,2 × emisión promedio de los últimos 6 meses + 0,3 × (inflación − 6) si supera 6 (espiral de expectativas) + 2 si hay default. Recorre el 12% del camino por turno.
- **Desempleo:** tiende a 7,5 + 0,25 × (inflación − 4) si la inflación supera 4. Velocidad: 4% por turno (lento).
- **Pobreza:** tiende a 33 + 1,5 × (desempleo − 7) + 2,2 × (inflación − 2). Velocidad: 8%.
- **Popularidad:** tiende a 50 − 3 × (inflación − 2) − 1,5 × (desempleo − 7) − 0,4 × (pobreza − 35) + 0,25 × (promedio de servicios − 50) + **luna de miel** (+12 al asumir, −1 por mes). Velocidad: 12%.
- **Servicios** (educación, salud y seguridad): −0,12 por mes sin inversión. Las mejoras rinden menos con corrupción alta (× (1 − corrupción/200)).
- **Reservas:** −0,1 por mes, más vencimientos de deuda en los turnos 6, 18, 30 y 42 (−2, −2, −3 y −3).
- **Corrupción:** −0,05 por mes. Cada mes hay una probabilidad de escándalo de corrupción/600 (5% con 30): popularidad −6, capital político −2 y todos los bloques −6.

## 6. Cartas

### 6.1. Tipos (✅ idea original)
- **Ley nueva**
- **Modificación** de una ley vigente (Etapa 4)
- **Derogación** de una ley vigente (Etapa 4)

🟡 E0: además, cada carta puede ser una **ley que queda vigente** o una **medida puntual** (no queda vigente y se puede volver a jugar después de N turnos de enfriamiento; por ejemplo, adelantos del BCRA y acuerdo de precios).

### 6.2. Estructura de datos de una carta (✅ implementada en `cards.json`)
- `id`, `nombre`, `categoria`, `descripcion`
- `tipo` (nueva / modificación / derogación)
- `mayoria` (simple / absoluta / especial)
- `decretable` (sí / no)
- `ideologia` (−100 estatista … +100 liberal)
- `costo_dinero` (se paga al aprobarse)
- `queda_vigente` y `enfriamiento`
- **`efectos`**: lista de `{stat, valor, demora, duracion}`. `duracion` 0 = una vez; N = cada turno durante N turnos; −1 = cada turno mientras la ley esté vigente. Stat especial `emision`.
- ❓ condiciones de aparición y consecuencias si se rechaza (Etapa 4 y 5)

### 6.3. Leyes vigentes (✅ idea, 🟡 forma)
Hay un registro de leyes activas con sus efectos recurrentes. Si una ley se deroga (o un DNU se cae), dejan de correr sus efectos recurrentes; los efectos únicos ya aplicados quedan.

### 6.4. Carta rechazada (🟡 E0)
No se aplican los efectos y se pierden **3 de capital político**. (Aprobada: **+2**.) ❓ Si algunos bloques empeoran su relación.

### 6.5. Las 18 cartas de prueba (🟡 E0, sin balance fino)
Economía: Subir el IVA · Recorte del gasto público · Quita de subsidios a la energía · Adelantos transitorios del BCRA · Acuerdo de precios · Baja de retenciones al campo · Reforma laboral · Acuerdo con el FMI · Cepo cambiario · Impuesto a las grandes fortunas.
Infraestructura: Fondo de obras con reservas. Salud: Construir hospitales. Social: Plan Primer Empleo · Aumento de asignaciones por hijo. Seguridad: Endurecer el Código Penal · Plan de policía de proximidad. Educación: Ley de financiamiento educativo. Institucional: Ley de Transparencia y Ficha Limpia.

Notas institucionales: las cartas tributarias, penales y electorales están marcadas como **no decretables**. El acuerdo con el FMI tampoco: por la Ley 27.612 tiene que pasar por el Congreso.

## 7. Congreso

### 7.1. Composición (✅)
257 diputados y 72 senadores, representados en **bloques**.

### 7.2. Bloques iniciales (🟡 E0, ficticios)
| Bloque | Ideología | Relación | Lealtad | Diputados | Senadores |
|---|---|---|---|---|---|
| Frente Oficialista (el tuyo) | 0 | 85 | 0,8 | 92 | 26 |
| Movimiento Nacional Popular | −60 | 28 | 0,6 | 78 | 25 |
| Alianza Republicana | +40 | 52 | 0,4 | 45 | 10 |
| Libertad Total | +85 | 38 | 0,5 | 18 | 3 |
| Federales del Interior | −10 | 55 | 0,2 | 14 | 6 |
| Izquierda Unida de Trabajadores | −95 | 15 | 0,9 | 5 | 0 |
| Coalición Cívica Renovadora | +15 | 52 | 0,3 | 5 | 2 |

Es un gobierno **en minoría** (92 de 257 y 26 de 72): siempre necesitás aliados. El oficialismo está en el centro para no casar al jugador con una ideología. ❓ Que el perfil o la elección inicial definan la ideología del oficialismo.

### 7.3. Estados y relación (✅ idea, 🟡 E0 números)
- Relación ≥ 65: **A favor**. De 35 a 64: **Neutral**. Menos de 35: **En contra**.
- Transición gradual: en un mismo turno, un bloque **no puede pasar de A favor a En contra** (ni al revés). ❓ Excepciones por eventos.
- Cada turno, la relación deriva un 4% hacia su relación base y ±0,03 por punto de popularidad sobre o bajo 50.
- Cuando se aprueba una ley por el Congreso, cada bloque cambia 7 × afinidad × (1 − lealtad/2), donde afinidad = 1 − |ideología del bloque − ideología de la carta| / 100 (va de −1 a 1).

### 7.4. Votación (✅ probabilidad visible; 🟡 E0 fórmula)
- **A favor** vota sí; **En contra** vota no.
- **Neutral** vota sí con p = 0,35 + 0,35 × afinidad + (popularidad − 50)/150 + (relación − 50)/60 + presión (acotada entre 0,03 y 0,97). Si no vota sí, vota no (60%) o **se ausenta** (40%).
- **Quórum:** mitad + 1 de los miembros presentes (129 y 37). Sin quórum, la ley se cae.
- La ley necesita aprobarse **en ambas cámaras**. La probabilidad que se muestra es **exacta** (enumera todas las combinaciones de neutrales) y coincide con la real (verificado en simulación).

| Mayoría | Regla (🟡 E0) |
|---|---|
| Simple | SÍ > NO entre presentes, con quórum |
| Absoluta | SÍ ≥ 129 en Diputados y ≥ 37 en el Senado |
| Especial (2/3) | SÍ ≥ 2/3 de los presentes, con quórum |
| ~~"Mayoría final"~~ | 🟡 E0: **se elimina**. Su función queda cubierta por la insistencia con 2/3 tras un veto (§9). |

⚠️ Simplificación: los bloques votan en bloque (sin disidencias individuales) y "en contra" nunca se ausenta para negar quórum. ❓ La táctica de "no dar quórum" puede volver como acción de la oposición.

### 7.5. Resultado medido en la simulación
Sin acciones, el Congreso rechaza ~20% de lo que mandás; con acciones bien usadas, entre 3% y 11%.

### 7.6. Elecciones de medio término (🟡 E0)
Se renueva el 50% de las bancas de cada bloque en Diputados y el 33% en el Senado. El oficialismo retiene su porción renovada × (0,5 + popularidad/100): con 50% de popularidad la mantiene, con 30% pierde 20% y con 70% gana 20%. Las bancas que gana o pierde se reparten entre los demás en proporción a su tamaño.

## 8. Capital político y acciones (✅ diferenciar por con qué se paga; 🟡 E0 costos)
**Capital político:** arranca en 8, máximo 20. Se regenera cada turno 2 + (popularidad / 25) (con 55%: +4). Ley aprobada +2, rechazada −3, escándalo −2, DNU caído −3.

| Acción | Costo | Efecto | Riesgo / límite |
|---|---|---|---|
| Convencer | 2 CP | +8 de relación (si el bloque está a ≤ 100 puntos ideológicos del oficialismo; si no, +2) | Barato, pero solo sirve con afinidad. ⚠️ Con el umbral actual califican casi todos los bloques; ❓ subir `afinidad_min` a 0,5 (≤ 50 puntos) |
| Negociar | 1 CP + 3 $ | +12 × (1 − lealtad/2) de relación | Corrupción +1,5 |
| Presionar | 3 de popularidad (6 si estás bajo 35) | +0,15 de probabilidad con todos los neutrales en la próxima votación | Sale caro si estás débil |
| Coalición | 6 CP; requiere relación ≥ 55 | El bloque queda A favor (relación 80) por 12 turnos | Si en 4 turnos no aprobás una ley afín a ese bloque, se rompe y su relación cae a 30 |

Límite: **2 acciones por turno**.

## 9. Veto e iniciativas de la oposición (✅; implementación en la Etapa 8)
El Congreso aprueba leyes propias; el jugador promulga o veta. Si veta, el Congreso puede insistir con 2/3 en ambas cámaras.

## 10. DNU (✅ modelo real; 🟡 E0 costos)
- Aplica una carta decretable salteando el Congreso. Cuesta **5 CP y 1 de popularidad**. No suma el +2 de ley aprobada ni mueve la relación de los bloques.
- No puede usarse en materia tributaria, penal, electoral ni de partidos políticos (cartas no decretables).
- Queda vigente salvo que **ambas cámaras lo rechacen**: 🟡 E0, cada turno en que los bloques En contra suman mayoría absoluta en las dos cámaras, cada DNU vigente tiene un 25% de chance de caerse.
- En la simulación, "DNU siempre que se pueda" rinde peor que gobernar por el Congreso (14,6% de buen gobierno contra 39%). ❓ Límite de usos o enfriamiento: hoy no hace falta.

## 11. Eventos (🟡)
- **Aleatorios** (🟡 E0, por mes): sequía 3%, crisis internacional 2%, boom de exportaciones 3%, inversión extranjera 2% e inundación 2%.
- **Condicionados** (🟡 E0, solo si ya estás mal): corrida cambiaria (reservas < 10, 10%), protestas sociales (pobreza ≥ 45, 15%), huelga general (popularidad < 35, 12%), conflicto docente (educación < 38, 15%) y colapso hospitalario (salud < 38, 15%). Son los que hacen que las derrotas sean posibles y explicables.
- **Programados:** elecciones (turno 23) y vencimientos de deuda (turnos 6, 18, 30 y 42).
- Escándalos de corrupción (§5.3).

## 12. Estados de crisis y derrota (✅ crisis como estados; 🟡 E0 umbrales)
**Niveles:** Estable → Riesgo → Crisis (umbrales en §5.2).

- **Hiperinflación:** entra con inflación ≥ 15% mensual (≈ 435% anual) y sale con 2 turnos seguidos bajo 8%. Mientras dura: popularidad −2 y pobreza +1 por mes.
- **Default:** entra cuando las reservas llegan a 0. Al entrar, popularidad −8. Mientras dura: recaudación −10%, meta de inflación +2 y no se pueden usar cartas que gasten reservas. Sale con 3 turnos seguidos con reservas ≥ 10.

**Vías de derrota:**
1. **Salida anticipada** (estilo 2001): popularidad ≤ 20 durante 3 turnos seguidos **y** al menos 2 crisis activas (hiperinflación y default cuentan como crisis). Aviso con popularidad < 27.
2. **Juicio político:** hay un detonante (escándalo en los últimos 3 turnos, hiperinflación o default) **y** los bloques En contra suman 2/3 en ambas cámaras (172 y 48). Aviso cuando la oposición supera el 50% de una cámara.
3. ❓ Otras vías.

Siempre hay advertencias previas. **Nunca una derrota sin explicación.**

## 13. Final del mandato (🟡 E0)
- **Nota (0–10):** promedio ponderado de cada estadística, normalizada entre un "peor" y un "mejor" valor. Popularidad 20% (15→65) · Inflación 15% (12→1) · Pobreza 15% (55→20) · Desempleo 10% (16→4) · Dinero 10% (0→50) · Educación, Salud y Seguridad 7,5% cada una (25→75) · Reservas 5% (0→40) · Corrupción 2,5% (70→10).
- **Buen gobierno:** nota ≥ 6. En la simulación, el mejor jugador simple llega al 39% de los mandatos.
- **Promesas de campaña (✅ en la v1):** se eligen 3 de 8; cada una suma +0,5 si se cumple y resta −0,5 si no. Inflación < 2% mensual · Pobreza < 30% · Desempleo < 6% · Educación ≥ 65 · Seguridad ≥ 60 · Reservas ≥ 35 · Gobernar sin DNU · No subir impuestos (no aprobar IVA ni quita de subsidios).
- **Etiqueta de gobierno:** ❓ reglas (Etapa 9).
- **Perfil presidencial (✅ en la v1; 🟡 E0 efectos):** quedan parejos en la simulación (de 40% a 44% de buen gobierno).
  - **Negociador:** negociar cuesta 1 $ menos y todos los bloques arrancan +5, pero regenera 1 CP menos.
  - **Economista:** inflación inicial −1 e inercia +30%, pero convencer cuesta +1 CP.
  - **Carismático:** popularidad inicial +8, pero la luna de miel dura la mitad.
  - **Reformista:** +0,10 de probabilidad con neutrales en leyes de mayoría absoluta o especial, pero los bloques con ideología < −30 arrancan −8.
- **Gabinete y ministros:** ⏸ después de la v1.

## 14. Interfaz y arte
- **Durante el desarrollo (✅):** todo con placeholders (Panel, Label con la fuente por defecto, ProgressBar y colores planos). Verde, amarillo y rojo por nivel; un color por categoría de carta.
- **Arte final (❓, Etapa 12):** ilustración editorial moderna con un toque de juego de mesa.
- **Pantalla principal (✅ esqueleto hecho en la Etapa 2):** barra superior (turno, fecha y capital político), estadísticas, noticias, 3 cartas, Congreso (resumen por bloque), acciones y "Finalizar turno".

## 15. Fuera de alcance de la v1
Gabinete, mods, modos alternativos, estadísticas globales online, localización.

## 16. Comercial (resumen)
- Premisa fácil de explicar y partidas que generan historias.
- Potencial para YouTube y Twitch (desafíos como "sin DNU" — ya es una promesa —, "sin subir impuestos" y "con oposición mayoritaria").
- **Riesgo:** que se vuelva una sucesión de sumas y restas.
- Sátira equilibrada y partidos ficticios. ⚠️ La simulación detectó una asimetría ideológica (ver §18).

## 17. Instrucciones para Claude en chats nuevos
Actuá como diseñador de juegos y asesor indie. Reglas:
1. No confundas propuestas (🟡/❓) con decisiones (✅).
2. Priorizá la simplicidad sin perder profundidad.
3. Proponé sistemas reutilizables y basados en datos.
4. Mantené el enfoque argentino.
5. Las estadísticas interactúan; nada de sumar y restar puntos sin más.
6. No generes cientos de cartas antes de cerrar los sistemas.
7. Sé crítico y proponé alternativas.
8. Señalá cuándo una simplificación distorsiona una institución real.
9. No inventes decisiones: compará opciones y recomendá una.
10. Trabajá por etapas, siguiendo `plan-desarrollo.md`.
11. Al cerrar decisiones, indicá qué secciones de este documento hay que actualizar.
12. Ya se programa (Etapa 2 en adelante). Las fórmulas de fin de mes viven en `scripts/sistemas/economia.gd`, port 1:1 de `sim/motor.py`; el test `tests/test_etapa3.tscn` (F6) verifica que den idéntico a `tests/referencia_etapa3.json` (generada con `python sim/referencia_etapa3.py`). Las reglas viven en `4-years/data/*.json`; el simulador `sim/motor.py` es la referencia de las fórmulas que se portan a Godot en la Etapa 3. Si cambia una regla, actualizá el JSON, volvé a correr `sim/simular.py` y actualizá este documento.

## 18. Pendientes detectados en la simulación (Etapa 1)
Ver `sim/INFORME_ETAPA_1.md`.
- ⚠️ **Asimetría ideológica:** jugar solo cartas estatistas termina en default el 55% de las veces (8% de derrotas); jugar solo cartas liberales nunca pierde, pero rinde poco (19% de buen gobierno). ❓ Decidir si es un trade-off buscado o si se agrega una carta estatista de reservas.
- ⚠️ La hiperinflación casi no aparece con estrategias simples.
- ⚠️ Con 18 cartas el mazo se agota alrededor del turno 30.
- ⚠️ Al superávit fiscal no se le saca provecho.
- ⚠️ Planificar rinde poco todavía (un jugador que mira adelante no le gana al azar).
