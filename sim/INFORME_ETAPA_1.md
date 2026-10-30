# Etapa 1 — Informe de simulación

**Script:** `sim/motor.py` (reglas) + `sim/simular.py` (estrategias). Lee los mismos JSON que Godot (`4-years/data/`).
**Correr:** `python sim/simular.py 1000` → imprime la tabla y guarda `resultados.json`.

## Resultado final (1000 mandatos por estrategia; 100 para "inteligente")

"Buen gobierno" = terminar el mandato con nota ≥ 6.

| Estrategia | Derrota | Buen gobierno | Nota media | Default alguna vez | Popularidad < 25 alguna vez |
|---|---|---|---|---|---|
| Pasar siempre (no jugar cartas) | 11,2% | 0% | 3,4 | 31,8% | 28,1% |
| Aleatoria | 1,2% | 35,6% | 5,7 | 5,8% | 7,9% |
| Siempre la más barata (+ acciones) | 0,1% | 39,2% | 5,8 | 2,1% | 5,7% |
| Solo cartas estatistas (+ acciones) | 8,2% | 6,6% | 4,3 | 55,5% | 27,4% |
| Solo cartas liberales (+ acciones) | 0,0% | 18,9% | 5,5 | 0% | 2,5% |
| Siempre la más popular | 4,6% | 26,7% | 5,5 | 3,7% | 58,0% |
| DNU siempre que se pueda | 2,3% | 14,6% | 5,1 | 8,2% | 25,2% |
| "Inteligente" (mira 8 turnos adelante) | 0% | 28% | 5,5 | 4% | 6% |

**Criterio de la Etapa 1:** ✅ ninguna estrategia simple gana siempre (la mejor llega a 39% de buen gobierno) y ✅ la derrota no es ni imposible ni segura (de 0% a 11% según cómo juegues). No jugar es la peor opción, que es lo que queremos.

**Otros chequeos:**
- La probabilidad de aprobación que se muestra coincide con la real (ejemplo: 0,599 mostrada contra 0,603 en 20.000 votaciones).
- El Congreso rechaza el 20% de las leyes si no hacés nada y entre 3% y 11% si usás acciones: negociar sirve.
- Los perfiles presidenciales quedan parejos (de 40% a 44% de buen gobierno).

## Problemas que encontró la simulación y cómo se ajustaron

1. **Default casi seguro (93%) aunque no hicieras nada.** Las reservas se drenaban más rápido de lo que se podían recuperar. → Bajé el drenaje y los vencimientos, y agregué cartas que suman reservas: *Acuerdo con el FMI* (liberal) y *Cepo cambiario* (estatista).
2. **La caja crecía sin límite.** Las cartas de ajuste recaudaban mucho más de lo que costaban las de gasto. → Bajé los efectos recurrentes y aumenté el déficit base.
3. **Nadie perdía nunca.** La popularidad casi no bajaba de 35. → Le di más peso a la inflación en la popularidad (realista para Argentina) y agregué **eventos condicionados** que castigan solo si ya estás mal: corrida cambiaria (reservas < 10), protestas (pobreza ≥ 45), huelga general (popularidad < 35), conflicto docente y colapso hospitalario (servicios < 38).
4. **El Congreso aprobaba casi todo (falla de mi propia regla).** Si los neutrales que no te apoyan se ausentaban, el oficialismo (92) siempre le ganaba a la oposición dura (83) por mayoría simple. → Ahora el neutral que no te apoya vota en contra (60%) o se ausenta (40%).
5. **Sesgo ideológico.** Al principio la estrategia estatista perdía el 32% de las veces y la liberal nunca, lo que choca con la regla de sátira equilibrada. → Agregué *Impuesto a las grandes fortunas* (recaudación estatista) y costos a degradar la salud y la educación (eventos). Ahora: estatista 8% de derrotas y 6,6% de buen gobierno; liberal 0% de derrotas pero solo 18,9% de buen gobierno.

## Pendientes que deja la Etapa 1 (no bloquean la Etapa 2)

- ⚠️ **Asimetría ideológica residual:** el camino estatista puro sigue siendo más riesgoso (default 55%) y el liberal puro, más seguro pero mediocre. Es defendible como "trade-off" (riesgo y alto techo social contra estabilidad y servicios degradados), pero conviene decidirlo a conciencia. Opción: una carta estatista de reservas más fuerte (por ejemplo, un swap con China) o que el ajuste también tenga una vía de derrota (estallido social).
- ⚠️ **La hiperinflación es casi inalcanzable (0%)** con estrategias simples. Está bien que sea rara, pero hoy solo aparece con emisión extrema. Revisarlo cuando haya más cartas de gasto.
- ⚠️ **El mazo se agota:** con 18 cartas, alrededor del turno 30 ya se jugó casi todo. Por eso "aleatoria" rinde tanto: termina jugando todo. Con 60 a 100 cartas (Etapa 11) esto cambia, y hay que volver a simular.
- ⚠️ **Al superávit no se le saca provecho:** la caja por encima de 50 no sirve para nada. Hacen falta cartas que gasten el superávit (baja de impuestos, obra) o que el superávit ancle la inflación.
- El jugador "inteligente" no le gana al azar, lo que indica que la **planificación todavía rinde poco**. Es esperable con pocas cartas; revisarlo en la Etapa 11.
