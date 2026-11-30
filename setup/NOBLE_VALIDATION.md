# D1 — Validación parcial en Noble x86_64

29 de noviembre de 2026. Revisión de Foundation con C4.1:
`06aafc1c3dd7bde1a693ea60417d1eb047fd26c0`.
Entorno desechable Ubuntu Base 24.04.5 amd64, obtenido de
[cdimage.ubuntu.com](https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/)
y comprobado con el SHA256SUMS publicado por Ubuntu:
`e77b6f10c2590cef872b33ee9f635a0e3fd1f57fb074c0e52b5c7f56147a0c86`.
Namespace de usuario, PID, IPC y UTS mediante bubblewrap, root mapeado
al UID sin privilegios del ejecutor; no se montó HOME ni Workstation.
No es una VM con usuarios/grupos de sistema completos.

| Prueba | Evidencia |
| --- | --- |
| os-release, uname, getconf | Ubuntu 24.04.5 LTS, x86_64, glibc 2.39. |
| APT | Índices reales de Noble/updates/security/backports, incl. universe; con usuario de descarga root sólo dentro del namespace. Se instalaron Git y curl en el rootfs temporal. |
| plan Foundation | 8 satisfechos, 4 avisos, 0 bloqueos; ABI Tree-sitter 2.39 coincide. No certifica las herramientas. |
| install | Aplicó cinco enlaces C3, inició el módulo base y APT instaló varios paquetes. Falló el postinst de fontconfig-config al hacer chown de /usr/local/share/fonts a un grupo no mapeado (Invalid argument); libfontconfig1/fontconfig quedaron sin configurar. |
| Estado | schema=4, applied_commit vacío, pending_commit=C4.1. No se marcó éxito ni se alteraron las selecciones opcionales. |
| Recuperación | backups listó los cinco registros applied; restore 000000000001 --dry-run mostró la restauración del enlace zshrc y no la ejecutó. |
| Candidatos D2 | APT real: tmux 3.4-1ubuntu0.2, btop 1.3.0-1; todos los nombres de bibliotecas GTK/ALSA t64, NSS y demás dependencias de Code/Zen declarados en modules.conf para Noble tienen candidato. |

No se parcheó el postinst, no se omitió el chown ni se alteró el UID/GID del
anfitrión. La limitación es del aislamiento sin mapeo de múltiples grupos,
no evidencia de que fontconfig falle en Workstation. Pendientes: instalación
completa como usuario normal en una VM/rootfs capaz de manejar propietarios,
repetición, doctor, preparación integral Mason, GUI, HDL y actualización
desde la instalación v1.0.0. Las pruebas simuladas de CI no sustituyen D1.
