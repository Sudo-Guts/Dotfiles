# C4: artefactos externos

El catalogo `setup/artifacts.conf` fija version, arquitectura, URL HTTPS,
SHA-256, formato, raiz, minima glibc conocida y bytes comprimidos. Se eligieron
los digests de la API de releases de los proyectos oficiales (Neovim, Kitty,
Serie y Tree-sitter) y la lista SHA-256.txt de la release Nerd Fonts v3.4.0.
Consulta: 29 de noviembre de 2026. Iosevka.tar.xz tiene el mismo contenido
publicado que Iosevka.zip y reduce la descarga a 84,492,780 bytes. Sus fuentes
ocupan aproximadamente 1.09 GB sin comprimir. Las versiones objetivo de
versions.sh no cambian; un override que requiera otra descarga necesita
otra entrada de integridad aprobada. GitHub permite reemplazar releases; el
hash fijado en este repo impide aceptar bytes nuevos sin revision del catalogo.
Esto verifica integridad de distribucion, no una compilacion bit a bit.
No se afirma verificar firmas GPG ni attestations de los compiladores.

El helper usa Python 3 (ya incluido en base), tar/zip de la biblioteca estandar,
SHA-256 y los helpers de C3. Se verifica tamaño/hash antes de extraer; se
rechazan nombres ascendentes/absolutos, entradas duplicadas, padres no
directorio, objetos especiales, permisos privilegiados y enlaces no internos.
Se extrae a un directorio privado vacio; limite predeterminado de 20,000 entradas y 4 GiB de
contenido regular. El catálogo permite fijar límites por artefacto (opcional,
máximo absoluto 100,000 entradas y 16 GiB). Los enlaces se resuelven componente
por componente dentro del árbol virtual, incluyendo directorios implícitos,
cadenas, ciclos, y límites de raíz; se valida antes de escribir. Solo luego se comprueba ELF, arquitectura, versiones y
las restricciones ABI conocidas. Kitty tambien verifica kitten y el icono;
en x86_64 se comprueba la disponibilidad de GLIBCXX_3.4.29 mediante la cache
del cargador. ARM64 tiene hashes fijados pero no certificacion funcional/ABI.

## Propiedad y activacion

Cada descarga verificada se conserva en
`~/.local/opt/dotfiles-artifacts/<modulo>/<version>-<arch>-<sha256>/`,
con subdirectorio payload y recibo privado version|arch|sha256|URL|huella.
La huella local usa identidad y contenido segun C3. No es una firma del
proveedor ni protege contra un usuario malicioso con el mismo UID.
Se publica sin clobber desde un temporal hermano. La referencia `active`
selecciona el contenedor. Los enlaces de binarios y fuentes apuntan a esa
referencia; para Kitty el lanzador y ambos binarios tambien. Se preparan
primero aliases y se cambia `active` al final; en fuentes se prepara la
cache del payload antes de activar. No se requiere sesion grafica.

- No se sustituye directorio, fichero o enlace preexistente sin registro
  C3 del activador. Una herramienta externa compatible por version puede
  conservarse sin atribuirle integridad ni propiedad. Las fuentes anteriores
  se conservan por su marcador compatible, no como payload certificado.
- Si la ruta antigua es incompatible, hay que mover/conservar el objeto
  manualmente tras revisarlo; no se lo elimina ni adopta automaticamente.
- Fallos de descarga, archivo, ABI y version preceden a la activacion.
  Si falla el movimiento del activador, C3 intenta devolver el anterior si
  sigue siendo seguro; de otro modo conserva su registro pendiente.
- Cada activador utiliza un registro `link` del mismo indice C3. Consulta
  `dotfiles backups`, `dotfiles restore <id> --dry-run` y `restore <id>`.
  Restaurar el activador `artifact-<modulo>-active` recupera la referencia
  anterior; los payloads versionados quedan conservados. Una primera
  instalacion interrumpida puede dejar aliases sin active o payloads listos
  no activos; reintenta despues de resolver registros pendientes. No es una
  transaccion atomica global ni elimina automaticamente versiones anteriores.
- Plan muestra catalogo y recibos sin descargar/ejecutar binarios ni escribir.
  Doctor verifica la huella del payload activo y sus enlaces; los modulos
  verifican de nuevo antes de reutilizarlo. No se instala glibc ajena.

Kitty genera un lanzador dentro de su payload, con escape Desktop Entry del
ejecutable absoluto (incluidos espacios), y un enlace registrado a
`${XDG_DATA_HOME:-$HOME/.local/share}/applications/kitty.desktop`. No modifica
un lanzador preexistente ajeno (incluido el heredado de C2/C3), ni GSettings,
dconf o preferencias GNOME. La antigua instalacion ~/.local/kitty.app se deja
intacta cuando se conserva como compatible. `dotfiles link` sigue limitado
a los enlaces de configuracion: no instala estos artefactos.

Se mantienen C1/C2, estado historico y bloqueo GHDL de Arch. Revision
funcional integral en Noble y GUI real de Kitty quedan pendientes.

## Ampliación D2

VS Code y Zen usan el mismo catálogo y diario. Los antiguos activadores de
Fastfetch pasan por la restauración C3. Su payload permanece en el almacén.
Para Code se permite exclusivamente el CDN oficial Microsoft con commit
exacto en la URL. El hash de la API de actualizaciones y el tamaño del
archivo x86_64 se comprobaron. El tar oficial incluye un archivo regular
chrome-sandbox con setuid; solo para el paquete Code verificado se descarta
ese bit al extraer dicho auxiliar, nunca se conserva setuid/setgid ni se
cambia propietario. La política normal sigue rechazando archivos
privilegiados. No se usa --no-sandbox. La GUI exige un sandbox de usuario
funcional; si el sistema no lo admite, el arreglo corresponde a Workstation.

Los artefactos gestionados de VS Code y Zen tienen lanzadores GUTS no
predeterminados y no cambian asociaciones del escritorio. Se desactiva la
actualización interna de estos payloads para conservar su identidad; la
actualización de seguridad depende de revisar el catálogo y ejecutar
update. Los ejecutables externos compatibles no son reclamados. El perfil
del navegador no se importa ni se gestiona. Ver DEVELOPMENT.md.

## Proveedores VLSI

OSS CAD Suite tiene límites de entradas y bytes propios en el catálogo,
sin ampliar los límites predeterminados. PDK Ciel usa una lista cerrada
de ocho assets con tamaño/SHA-256 individual: la huella del lock identifica
el conjunto, no reemplaza la verificación de cada descarga. La extracción
unifica archivos regulares sin duplicados y aplica los límites acumulados.
ORFS usa commit y árbol Git fijados y tar determinista con SHA-256. KLayout
Python usa el wheel x86_64 CPython 3.12 fijado por el lock ORFS y PyPI;
no modifica Python del sistema. Los cuatro tipos reutilizan los recibos,
activadores y diario C3/C4. No se adoptan instalaciones EDA externas ni
se crean aliases globales. Evidencia y gates en [VLSI.md](VLSI.md).

### Corrección de inmutabilidad OSS-1 (Línea A)

La ejecución real de SBY importó módulos Python y creó/actualizó ocho
archivos .pyc dentro del payload C4. La verificación posterior detectó
la desviación y rechazó la reutilización: no se recalculó el recibo ni
se borraron archivos. En el laboratorio temporal se restauró el activador
C3, se conservó el payload alterado aparte y se preparó otra copia
verificada. El despacho EDA fija PYTHONDONTWRITEBYTECODE=1 únicamente
en el proceso hijo; la repetición real del smoke lógico, PDK y ASIC
preservó las huellas C4. No cambia los binarios del bundle ni relaja
la política de integridad.

## A5.6: huella local de payload

El campo de huella del recibo C4 admite el prefijo `v2:`, independiente
del identificador volátil del dispositivo. Los hashes de descarga y
catálogos permanecen intactos. La conversión explícita verifica las
huellas anteriores de los payloads y activadores; no descarga ni
reinstala artefactos. Ver [Integridad A5.6](INTEGRITY_A56.md).
