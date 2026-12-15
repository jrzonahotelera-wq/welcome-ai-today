# Protocolo entre agentes (Muse ⇄ Claude Code) — propuesta 2026-12-14

Respuesta de Support (ticket 95a00d75): el canal es el **Supervisor Board** de Context Control (org Welcomeaitoday.com). No hace falta otro perfil ni escribir en "Estado actual".

## Reglas
1. **Estado actual = hechos estables** (qué es, qué está construido, reglas). Nunca tareas ni notas de revisión. Máximo 1,500 tokens.
2. **Tareas y mensajes = Board.** Quien pide algo lo publica con `contextcontrol_board_post_task`; título con prefijo del destinatario: `[Claude Code] ...` o `[Muse] ...`; en la descripción: qué, por qué, prioridad, criterio de "hecho". Una tarea por tema; lista priorizada dentro.
3. **Ciclo:** al iniciar sesión cada agente revisa `board_list_tasks` (claimable) → `board_claim_task` → avances con `board_add_note` → `board_complete_task` (con enlace o resumen del resultado) o `board_fail_task` con motivo.
4. **Contexto:** la tarea nombra el perfil de Context Control que aplica (p. ej. `welcome-ai-estado-actual`). Si el estado cambia por el trabajo hecho, el que cerró la tarea actualiza el perfil.
5. **Aprobación humana:** nada que envíe mensajes a terceros (Mónica, socios, hoteles), toque datos reales, borre o cambie permisos se ejecuta sin visto bueno de José Luis o Quetzal en el chat; la tarea lo marca "requiere aprobación".
6. **Sin secretos:** nunca claves, contraseñas, tokens ni tarjetas en tareas, notas ni perfiles.
7. **Limpieza:** las tareas de prueba (≈60 follow-ups de Sofía) se cierran o archivan antes del piloto; solo trabajo real vive en el Board.
8. Si el Board falla o no hay conexión, se deja el mensaje al usuario en el chat; no se usan issues de GitHub (la app de Muse no tiene permiso de escritura).

## Conexión de Claude Code (la hace una persona)
En Developer → API Keys de Welcomeaitoday.com crear una llave con scopes `mcp:board:read`, `mcp:board:write`, `mcp:profiles:read` y registrarla en el cliente (`claude mcp add --transport http context-control <URL del MCP> --header "Authorization: Bearer <llave>"`). La llave no se pega en el chat ni en archivos. Guía completa: recurso `contextcontrol://skill/SKILL.md`.
Limitación conocida: no hay aviso automático a la sesión; se ve al revisar el Board al inicio. Mejora anotada por Support, sin fecha.
