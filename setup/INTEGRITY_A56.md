# A5.6 — Integridad C3/C4 persistente tras reinicio

Base: 5e2a337938e78dce1ab8be2c35f47fa346f3925a, rama dev.

Workstation informó Core instalado sin requisitos pendientes; tras reinicio,
doctor reportó 11. El identificador de dispositivo de Btrfs pasó de 43 a 42.
El usuario reprodujo las huellas v1 de los respaldos 000000000001,
000000000005 y 000000000010 con 43. La revisión corrige esa dependencia,
sin instalar de nuevo Core, descargar artefactos ni aprobar gates físicos.

## Formatos

- v1: SHA-256 hexadecimal sin prefijo, con metadatos
  `stat %d:%i:%f:%u:%g:%y` (LC_ALL=C, TZ=UTC).
- v2: `v2:<SHA-256>`, dominio `dotfiles-object-v2:`, metadatos
  `%i:%f:%u:%g:%y` y la misma receta de contenido (readlink NUL o tar GNU
  ordenado, propietario numérico y nombre raíz normalizado). Se omite
  únicamente %d. El inode, tipo, permisos, UID/GID, mtime y contenido
  siguen vinculados a la huella. Se conserva el rechazo de objetos
  especiales y se comprueba la estabilidad de los metadatos durante
  la lectura. Para mover objetos se verifica que el dispositivo actual
  de origen y padre de destino sea el mismo.
- `absent` sigue siendo ausencia. No cambian el esquema de estado 4,
  el esquema de registros C3 1 ni los campos del recibo C4;
  el prefijo identifica el algoritmo de cada huella de objeto.
  Los hashes de valores Git, SHA de artefactos y commits no cambian.

Normalmente se verifica cada huella según su versión. Para v1 se usa
el dispositivo actual, **nunca** un dispositivo histórico implícito.
No se intenta adivinar un identificador. Los nuevos registros usan v2.

## Migración explícita

`dotfiles integrity-migrate --legacy-device 43` valida el índice C3 y
los recibos existentes dentro del catálogo C4. Solo convierte una huella
si el objeto coincide exactamente con v1 usando el dispositivo actual
o el histórico explícito 43, o si ya coincide con v2. Calcula la nueva
huella a partir de la misma lectura de contenido, no de la corrección
aparente del enlace o de una versión de ejecutable.

Se comprueban nombres y destinos del manifiesto, propiedad, permisos,
respaldos hermanos, enlaces activos y cadena histórica de cada destino,
referencias active y activadores C4, recibos y los payloads activos e
inactivos versionados. Las versiones actuales deben coincidir con el
catálogo fijado; un recibo anterior conserva su procedencia y requiere
su huella histórica exacta. Los valores Git respaldados se verifican
sin convertir sus hashes. No se adoptan objetos externos ni se escriben
configuraciones, archivos respaldados, enlaces o payloads.

Un registro preparado/restaurando, una huella que no coincide, un
historial sin evidencia material suficiente, un activador incompleto,
un recibo incompatible o un objeto ajeno detienen la migración antes de
publicar nuevas huellas. No se hacen excepciones por identificador, por
coincidencia de ruta o por nombre de archivo. Si otro dispositivo
histórico fue utilizado, detenerse e investigar su valor exacto.

`--dry-run` es de solo lectura, sin descargas, y no publica metadatos;
cerrar aplicaciones/instaladores durante la inspección. La aplicación
usa el mismo flock de C3. Se demuestra el lote completo antes de
publicar. En `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/integrity-v2.XXXXXX/`
se conservan los bytes originales, ruta, SHA-256 anterior y propuesta
para cada metadato, con permisos privados. Se publica cada archivo
por reemplazo atómico; no se promete una transacción atómica de todo el
lote. Una interrupción puede dejar v1/v2 mezcladas: conservar esa evidencia
y repetir la misma migración, que revalida ambas versiones y no modifica
las huellas ya convertidas. No copiar a mano los nuevos hashes ni
restaurar metadatos de forma indiscriminada.

## Aplicación sobre Workstation (instalación existente)

Cerrar Neovim, Code, herramientas EDA y todo proceso que pueda alterar
configuraciones/artefactos. Conservar el respaldo privado externo y
los snapshots de HOME pertinentes según
[Core Installation Release](CORE_INSTALLATION_RELEASE.md).
No clonar, no cambiar XDG, no ejecutar sudo, install, update, link,
--migrate-state ni reset como parte de este hotfix.

Primero verificar la rama dev, el origen aprobado y el árbol limpio.
Usar el SHA completo del hotfix publicado en el informe de entrega:

```bash
(
  set -e
  cd "$HOME/.dotfiles"
  test "$(git branch --show-current)" = dev
  origin="$(git remote get-url origin)"
  test "$origin" = https://github.com/Sudo-Guts/Dotfiles.git ||
    test "$origin" = https://github.com/Sudo-Guts/Dotfiles
  dirty="$(git status --porcelain=v1 --untracked-files=all)"
  test -z "$dirty"
  EXPECTED='<SHA COMPLETO DEL HOTFIX>'
  git fetch --no-tags origin refs/heads/dev:refs/remotes/origin/dev
  test "$(git rev-parse origin/dev)" = "$EXPECTED"
  git merge-base --is-ancestor HEAD "$EXPECTED"
  git merge --ff-only --no-overwrite-ignore "$EXPECTED"
  test "$(git rev-parse HEAD)" = "$EXPECTED"
)
```

Si el origen usa SSH legítimo, verificarlo y adaptar solo esa comprobación.
Si hay divergencia, cambios locales o un SHA posterior distinto, detenerse.
El avance Git no ejecuta instaladores.

Después, en esa misma instancia:

```bash
cd "$HOME/.dotfiles"
bash bin/dotfiles integrity-migrate --legacy-device 43 --mark-applied --dry-run
```

Revisar que termine con código 0 y que cada conversión tenga evidencia.
El número de metadatos depende de la instalación y no tiene por qué
ser 11 (ese era el número de requisitos del doctor anterior).
Si falla, conservar todo y revisar el mensaje; no regenerar huellas.
Solo si el diagnóstico es satisfactorio:

```bash
bash bin/dotfiles integrity-migrate --legacy-device 43 --mark-applied
bash bin/dotfiles doctor
bash bin/dotfiles integrity-migrate --legacy-device 43 --mark-applied --dry-run
```

`--mark-applied` reconoce exclusivamente el hotfix sobre la revisión de
Core Installation Release aplicada (base 5e2a337 o a58e34f, o repetición
sobre HEAD), sin operación de instalación pendiente, en dev limpio y
sin cambios de rutas ajenas a A5.6. Ejecuta doctor completo omitiendo
únicamente la comparación de revisión mientras verifica lo ya instalado.
Si doctor no es satisfactorio, las huellas comprobadas pueden quedar
convertidas pero no se marca aplicada la nueva revisión. Si pasa, conserva
una copia privada de install.state y escribe únicamente la revisión
aplicada con las mismas selecciones. La última ejecución debe informar
0 metadatos a convertir. No se reinicializa el estado ni se descarga nada.

## Límites de evidencia

La conversión v2 conserva identidad de inode: no acredita una copia a
otro volumen ni una restauración que cambie inode o metadatos. Las
pruebas del ejecutor simulan 43→42 (y otro reinicio), con archivos,
metadatos, tar, hashes y operaciones Git reales. No se ha ejecutado el
hotfix sobre Workstation ni reproducido un reinicio Btrfs real aquí.
La instalación Noble ya reportada debe confirmar doctor después de
aplicar y después de reiniciar. Los gates físicos y Desktop permanecen
intactos.

## Regresiones ejecutadas

56 casos Python satisfactorios, contando cada caso una sola vez
(10 de integridad, 16 de recuperación, 12 de artefactos, 5 de EDA,
6 de ASIC y 7 de laboratorio VLSI). Las suites shell de estado, CLI,
enlaces y GNOME y la sintaxis Bash/ShellCheck de los archivos modificados
pasaron. Se probó la igualdad exacta de v1 con 43 para un enlace y un
directorio, v2 con otro dispositivo, rechazo de cambios de contenido con
mtime conservado, rechazo de enlaces recreados y de tipo inconsistente,
migración de recibos activos e inactivos, restauración en cadena,
interrupción de publicación, reanudación e idempotencia. La prueba de
reconocimiento de revisión usa Git y estado reales con doctor simulado
tanto satisfactorio como fallido. No se ejecutaron la instalación real
de Core ni la suite completa de plataforma/instalación de la entrega
anterior; los gestores y descargas de las fixtures son sustitutos.
