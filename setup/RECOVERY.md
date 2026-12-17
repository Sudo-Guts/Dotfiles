# C3: propiedad y recuperacion de configuraciones

Dotfiles protege los objetos de su manifiesto y las claves Git que administra.
No es un sistema general de respaldo. Snapper de Workstation protege la raiz,
no necesariamente HOME; los respaldos de Dotfiles son locales al usuario.

## Consultar antes de aplicar

```bash
dotfiles plan
dotfiles backups
dotfiles backups 000000000001
dotfiles restore 000000000001 --dry-run
```

Los identificadores son ejemplos: usa el que entregue tu indice. Plan,
backups y restore --dry-run son de solo lectura: no crean el directorio de
estado ni adquieren el bloqueo. Doctor informa operaciones incompletas sin
repararlas. Los errores de Core siguen siendo errores.

Para recuperar exclusivamente el objeto inspeccionado:

```bash
dotfiles restore 000000000001
```

Usa un usuario normal. Restore no ejecuta instaladores, sudo, gestores de
paquetes, fetch, reset ni cambios de rama. Adquiere el mismo install.lock
que link/install/update y repite las comprobaciones. En Arch puede recuperar
objetos de usuario sin levantar el bloqueo obligatorio de GHDL.

## Propiedad y destinos

El manifiesto de enlaces sigue siendo `setup/manifest.sh`. Se admiten HOME
y XDG_CONFIG_HOME absolutos, incluido un XDG externo declarado por el usuario
y nombres con espacios. Se rechazan padres simbolicos inesperados, rutas
fuera de esas raices, destinos que contienen o estan dentro del repositorio
o del directorio de estado, destinos superpuestos, propietarios incompatibles
y tipos no soportados. No se sigue el ultimo componente para respaldarlo.

| Clasificacion | Contrato |
|---|---|
| absent / ausente-antes-administrado | Se puede crear un enlace al solicitar link/install. Se registra la ausencia anterior. |
| administrado | El enlace coincide con su registro y con el origen deseado; no se cambia. |
| actualizar | El enlace aun coincide con lo que produjo un registro anterior, pero cambio el origen declarado; se respalda antes de sustituir. |
| compatible-sin-indice | Coincide con el origen, pero no hay evidencia de propiedad logica. Se conserva sin reclamar propiedad. |
| file, directory, enlace-ajeno, enlace-roto | Preexistente sin propiedad logica demostrada. Una operacion explicita de aplicacion anuncia y registra el respaldo hermano antes de moverlo. No se sobrescribe silenciosamente. |
| conflicto | Un objeto presente ya no coincide con la huella posterior del registro activo. Se bloquea la sustitucion y la restauracion incompatible. |
| pendiente | Se requiere inspeccion y recuperacion del registro antes de otro cambio. |

La identidad de filesystem no equivale a propiedad logica. Un enlace
coincidente anterior a C3 no se adopta mediante una marca inventada. La
huella de un enlace usa su identidad, metadatos y destino textual, no los
bytes del arbol al que apunta. Una revision nueva del repositorio no cambia
por si sola la propiedad del enlace.

## Indice y respaldos

```text
${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/
  install.state                 # contrato existente, esquemas 1-4
  install.lock                  # bloqueo compartido
  backups/                      # modo 0700
    000000000001/               # modo 0700, ID creciente
      meta                      # datos key=value, modo 0600
      status                    # modo 0600; reemplazo atomicamente
    000000000002/
      meta
      status
      values                    # solo Git: valores anteriores separados por NUL
```

Cada registro contiene schema=1, kind (link/git/revision), operation
(link/install/update), date en UTC, commit, previous (revision aplicada
anterior cuando se conoce), object, destination, backup, type, before,
after y source. No se ejecuta el archivo de metadatos. Las rutas con
caracteres de control no se admiten. Los IDs no son rutas libres.

- Para link, backup apunta a `<destino>.backup.XXXXXX/original`. La carpeta
  hermana se conserva en el mismo filesystem y tiene modo 0700. Si el
  destino no existia, before=absent y no hay payload original. El enlace
  preparado se llama next. Una restauracion guarda el enlace desplazado como
  replaced dentro de esa carpeta.
- Para git, backup=values designa un archivo privado relativo al registro.
  Before/after son SHA-256 de la secuencia de valores de esa clave. No se
  guarda una copia de .gitconfig ni otras claves.
- Para revision, before/after identifican HEAD anterior y candidato exacto,
  previous indica la revision aplicada antes del avance. No hay payload de
  paquetes ni snapshot completo de Git.

El registro completo se publica con un rename antes de sustituir un destino
o editar una clave. Para enlaces se prepara primero el siguiente enlace en
el directorio privado, se registra su huella y solo despues se mueve el
original y se activa el enlace preparado; los movimientos son sin
sobrescritura. La huella de archivos/directorios combina metadatos e
identidad del objeto raiz y contenido tar sin seguir enlaces simbolicos.
No se archiva un proyecto ajeno al objeto declarado. Un tipo especial no
soportado detiene el respaldo. Se conservan permisos y objetos mediante
movimientos, no se siguen los enlaces respaldados.

Los estados de objeto son prepared (intencion persistida), applied,
restoring y restored. El estado restored conserva el registro y la evidencia
del enlace desplazado; al restaurar explicitamente se devuelve el original
a su ubicacion mediante un movimiento, no se deja una segunda copia de
todo el directorio. Los valores Git anteriores siguen en el registro.
Los respaldos anteriores a C3 y las preparaciones no publicadas pueden
seguir como directorios hermanos sin indice; se informan sin inventar
propiedad ni importarlos automaticamente. No se borran respaldos antiguos.

## Recuperar un cambio incompleto

1. Ejecuta backups y plan, e identifica el ID que informa recuperacion
   pendiente. Inspecciona su meta y usa restore ID --dry-run.
2. Si el original sigue en su sitio, se puede cerrar el registro sin
   sustituirlo. Si se movio al respaldo y el destino sigue ausente, se
   verifica la huella y se devuelve. Si el enlace preparado se activo,
   debe coincidir exactamente con la huella registrada. Un fallo durante
   la sustitucion intenta devolver el original solo si el destino sigue
   ausente y el respaldo es verificable; si esto no es posible se mantiene
   el registro pendiente.
3. Si el destino, la ubicacion o el respaldo cambio, el programa rechaza
   la recuperacion. Conserva tus cambios en una ubicacion elegida por ti;
   no uses --force ni edites el indice para aparentar una coincidencia.
   En un conflicto que no puede resolverse con las huellas registradas,
   la recuperacion es manual a partir de los objetos conservados.
4. Los registros se recuperan por destino/clave en orden inverso al de los
   cambios activos; un registro anterior no puede saltarse otro mas reciente.
5. Despues de recuperar objetos pendientes, repite plan y la operacion
   install/update compatible con la revision. Restore no cambia por si
   mismo applied_commit ni pending_commit.

## Git global selectivo

Las ocho claves se declaran una sola vez en `lib/git-config.sh`:
push.autoSetupRemote, fetch.prune, pull.rebase, rerere.enabled, color.ui,
column.ui, branch.sort y tag.sort. Los valores objetivo son los anteriores.
Se elige el archivo global como en Git: HOME/.gitconfig, o
XDG_CONFIG_HOME/git/config si existe y el primero no; GIT_CONFIG_GLOBAL
puede indicar otro archivo absoluto bajo las raices permitidas. No se
sigue un archivo global que sea enlace simbolico; tampoco se modifica un
archivo de otro propietario. GIT_CONFIG, que cambia el ambito de consultas
de git config, debe estar desactivado.

Plan distingue ausente, preexistente, compatible, multiple y registro en
conflicto. Los valores existentes en otro archivo global o en un include
de una clave gestionada se consideran conflicto de alcance; no se reescriben
esos archivos. System, local, worktree y command no se administran; sus
valores pueden prevalecer en su ambito. Una clave implicita sin valor
explicito se rechaza en lugar de inventar una representacion recuperable.

Cada escritura utiliza git config --file y el bloqueo nativo de Git,
despues de registrar la secuencia original (incluyendo valores multiples,
vacios y saltos de linea). Una restauracion solo escribe esa misma clave,
no reemplaza el resto de la configuracion. Si se interrumpe al recuperar
varios valores, se puede continuar si los valores actuales coinciden con
el objetivo anterior o el prefijo exacto ya restaurado. Si no coinciden,
se bloquea. Una configuracion creada por Git puede conservar su archivo
vacio o secciones vacias despues de retirar una clave ausente originalmente.

No se gestionan user.name, user.email, credential, autenticacion, claves
SSH, tokens o identidades de gh. No se guardan esas claves como evidencia.
Los valores restaurables de las claves gestionadas son privados y no deben
copiarse a GitHub; dry-run muestra solamente los de la clave elegida.

## Actualizacion Git

Update valida HEAD, limpieza, estado, plataforma y destinos; adquiere
el bloqueo y realiza el fetch autorizado. Distingue fast-forward, rama
local adelantada y divergencia. No pierde commits locales. Antes de hacer
merge de un SHA distinto, extrae la revision con git archive a un temporal,
comprueba archivos/sintaxis y ejecuta exclusivamente las bibliotecas de
preflight de ese candidato, sin llamar instaladores. Se comprueban los
origenes en la copia candidata y los destinos efectivos del arbol vivo.
La revision candidata debe conservar el contrato de validacion implementado
desde C3; no es un sandbox contra codigo Git deliberadamente no confiable.

Solo si supera esa validacion se publica el registro de avance prepared y
se guarda pending_commit (applied_commit permanece anterior). Despues se
ejecuta merge --ff-only al SHA validado y, si avanza, el registro queda
advanced. El proceso se reinicia sobre la nueva revision. Si todo Core
termina y doctor confirma su estado, se escribe applied_commit, se borra
pending_commit y se marca completed (o reconciled si se aplico un descendiente).
Si el merge falla, se conserva HEAD y el intento preparado. Repetir update
con el candidato compatible puede reutilizar el registro. Si el merge ya
avanzo y falla un modulo, repetir install sobre esa revision puede concluir
el intento. Un registro revision se inspecciona, no se restaura como objeto
ni retrocede la rama.

La actualizacion no es atomica: los enlaces apuntan al arbol vivo, y APT,
Pacman y los instaladores de herramientas tienen sus propios efectos.
No se revierten versiones nativas, se eliminan paquetes ni se hace reset.
Para consultar configuraciones de una revision anterior puede usarse Git
show o exportar selectivamente a un temporal; no ejecutar un instalador
antiguo para recuperar el estado. El fetch de update puede actualizar
referencias remotas aunque el candidato luego sea rechazado.

## Limites

C3 no es un respaldo de HOME ni un mecanismo de proteccion ante perdida del
SSD. El indice y respaldos viven en almacenamiento local, fuera del repo.
La huella no certifica ACL/xattrs ni todas las propiedades de un sistema de
archivos; protege la identidad/contenido ordinario de los objetos. No se
promete una transaccion resistente a corte de energia o fallo de almacenamiento.
Flock coordina los comandos Dotfiles; aplicaciones ajenas pueden modificar
archivos entre inspeccion y operacion. Se revalidan huellas antes de los
movimientos y ediciones, pero no hay exclusividad frente a todos los
procesos del usuario. Si hay conflicto, no se promete rollback automatico.

Se preserva la lectura de estado 1-4. No se requieren interpretes nuevos
para link: se usan Bash, coreutils, GNU tar/find y flock; link ahora crea el
indice/bloqueo local si cambia objetos, pero no install.state. C4 extiende
el mismo indice a activadores de Nvim/Kitty/Serie/fuentes/Tree-sitter; ver
[artefactos](ARTIFACTS.md). No se toca GNOME, GSettings, dconf ni
Workstation. El backup de migracion de estado existente no se convierte
en un respaldo general restaurable por restore. Arch sigue bloqueado por
GHDL para Core.

## A5.6: huellas de objetos versionadas

Las nuevas huellas de enlace/archivo/directorio tienen prefijo `v2:`,
sin el identificador volátil de dispositivo. Los hashes Git no cambian.
Los registros v1 se leen con su algoritmo histórico; un cambio de
dispositivo exige migración explícita con evidencia de cada objeto.
Ver [Integridad A5.6](INTEGRITY_A56.md) para el procedimiento y límites.


## Retirada de enlaces de módulos

Al aplicar enlaces, el diario C3 verifica los destinos históricos de Tmux y
Fastfetch y sus dos activadores C4. Restaura el original si lo había y guarda
el enlace desplazado en `replaced`. Un registro alterado se trata como
conflicto y se analiza con `dotfiles restore <id> --dry-run`. Un destino sin
registro C3 queda fuera de la operación. Se conservan los recibos y payloads
C4 archivados.

Los esquemas 1–4 siguen siendo legibles. Los campos de módulos retirados se
vuelven a escribir conservando sus valores históricos. Solo RISC-V se usa
para seleccionar un módulo opcional. El perfil GNOME mantiene su respaldo y
retira su enlace de Tmux al reaplicar `dotfiles-desktop apply keybindings`.
