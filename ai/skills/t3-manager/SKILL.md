---
name: t3-manager
description: Gestión disciplinada de tareas técnicas y seguimiento de tiempo en t3 mediante herramientas MCP (t3_list_tasks, t3_create_task, t3_update_task_status, t3_timer), sin acceder nunca directamente a data.db. Usar al consultar pendientes, planificar o registrar subtareas técnicas, iniciar/detener bloques de trabajo o actualizar estados en t3.
---

# t3-manager — Gestión de tareas y time-tracking vía MCP

Skill global para operar **t3** (`~/.local/bin/t3`) desde agentes de IA de forma
segura, estructurada e idempotente mediante su servidor MCP (`t3 mcp`).

## Regla de oro (obligatoria)

- **NUNCA acceder directamente a `data.db`:** está estrictamente prohibido leer,
  consultar o modificar la base SQLite de `t3` (`~/.local/share/tui-task-traker/data.db`
  o `$T3_DB_PATH`) mediante `sqlite3`, scripts Python/Go, o herramientas de lectura
  de archivos.
- Toda consulta o mutación debe pasar exclusivamente por las **herramientas MCP de `t3`**
  (o por los subcomandos oficiales de la CLI `t3` únicamente si el entorno no expone MCP).

## Herramientas MCP disponibles

1. **`t3_list_projects`**: lista los proyectos disponibles (`key` y `name`).
2. **`t3_list_tasks`**: lista tareas con filtros opcionales:
   - `project`: clave de proyecto (ej. `CORE`).
   - `status`: un **único** valor de `backlog | todo | in_progress | done | canceled`.
     Si necesitás revisar pendientes activos e iniciales, invocá por separado
     `status: "in_progress"` y `status: "todo"` (no admite listas separadas por coma).
   - `cycle`: `active`, `none` o ID numérico de ciclo.
3. **`t3_create_task`**: crea una tarea nueva:
   - `title` *(obligatorio)*: título conciso, accionable y en imperativo.
   - `description`: contexto técnico, alcance o criterios de aceptación.
   - `project`: clave de proyecto (por defecto `CORE`).
   - `status`: `backlog` o `todo` (por defecto `todo`).
   - `priority`: `none | low | medium | high | urgent`.
   - `estimate_minutes`: estimación entera en minutos (`>= 0`).
4. **`t3_update_task_status`**: actualiza el estado de una tarea por su código:
   - `code` *(obligatorio)*: código de tarea (ej. `CORE-12`).
   - `status` *(obligatorio)*: `backlog | todo | in_progress | done | canceled`.
5. **`t3_timer`**: controla el cronómetro activo:
   - `action`: `start | stop | status`.
   - `code`: código de tarea (obligatorio cuando `action` es `start`).

## Flujo de trabajo recomendado

1. **Consultar antes de crear:** usá `t3_list_tasks` (`in_progress` y `todo`) para
   revisar el contexto actual y evitar duplicar tareas ya abiertas.
2. **Registrar tareas técnicas acotadas:**
   - Dividí iniciativas grandes en unidades concretas y verificables (idealmente
     de 15 a 90 minutos).
   - Asigná `estimate_minutes` realista, `priority` acorde al impacto y una
     `description` breve con el criterio de terminado.
3. **Mantener estados sincronizados:**
   - Al comenzar un bloque de trabajo: pasá la tarea a `in_progress` con
     `t3_update_task_status` (o iniciá el timer con `t3_timer` si el usuario pide
     time-tracking).
   - Al finalizar y verificar el cambio: marcá la tarea como `done` con
     `t3_update_task_status`.
   - Si una tarea queda bloqueada o descartada, actualizala a `todo` / `backlog`
     o `canceled` según corresponda, sin dejar estados inconsistentes.
