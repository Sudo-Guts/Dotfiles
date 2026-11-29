# Plataforma y preflight

La deteccion central prepara la portabilidad del bootstrap. No constituye
soporte completo de Arch ni certifica todas las versiones de Debian/Ubuntu.

## Interfaz

`lib/platform.sh` requiere las funciones de `lib/common.sh`. Cargarla no lee el
sistema ni crea archivos. Expone:

- `dotfiles_platform_detect [primary] [fallback] [architecture]`: identifica el
  sistema, devuelve 0 si los datos son validos o 1 con
  `DOTFILES_PLATFORM_ERROR`. No termina el proceso ni escribe archivos.
- `dotfiles_platform_report`: muestra los datos detectados.
- `dotfiles_platform_preflight install|update|link`: comprueba la operacion y
  termina con un error claro si no puede continuar. No instala herramientas.

Sin argumentos, la deteccion usa `/etc/os-release`, con
`/usr/lib/os-release` como alternativa solo si el primero no existe.
Un archivo principal invalido, ilegible o un enlace roto causa error; no se
mezclan datos de ambos archivos. La arquitectura procede de `uname -m`.

Los resultados son `DOTFILES_PLATFORM_ID`, `DOTFILES_PLATFORM_NAME`,
`DOTFILES_PLATFORM_VERSION`, `DOTFILES_PLATFORM_ARCH`,
`DOTFILES_PLATFORM_PACKAGE_FAMILY`, `DOTFILES_PLATFORM_ID_LIKE` y
`DOTFILES_PLATFORM_OS_RELEASE`. Los campos `DOTFILES_PLATFORM_VERSION_CODENAME`
y `DOTFILES_PLATFORM_UBUNTU_CODENAME` conservan la seleccion del repositorio
Docker existente. Cada deteccion reinicia los resultados anteriores.

Solo los ID `arch`, `ubuntu` y `debian` estan reconocidos para operaciones con
efectos persistentes. Una derivada conserva su ID real y `ID_LIKE` como dato
informativo; no hereda soporte. `VERSION_ID` es opcional, incluido Arch.

El lector valida asignaciones y los campos utilizados, admite comillas simples
y dobles y decodifica escapes de comillas dobles. No usa `source` ni `eval`,
no expande variables ni ejecuta sustituciones. Ignora claves desconocidas y
conserva el ultimo valor si una clave se repite. Rechaza bytes NUL, controles
en los valores utilizados y campos incompletos o mal formados.

Referencia del formato:
[os-release de systemd](https://www.freedesktop.org/software/systemd/man/latest/os-release.html).

## Politica por comando

| Comando | Ubuntu/Debian | Arch | ID desconocido o derivada |
|---|---|---|---|
| `plan` | Consulta APT y preflight local, sin efectos | Informa proveedores y bloqueo GHDL, sin alterar bases | Informa distribucion no soportada |
| `install`, `update` | Preflight APT y flujo existente | Rechazo temprano por GHDL obligatorio sin proveedor aprobado y validado | Rechazo antes de escribir |
| `link` | Enlaces y respaldos existentes | Permitido sin backend de paquetes | Rechazado |
| `doctor` | Informa plataforma y conserva diagnostico | Usa comandos Arch y registra modulos pendientes | Informa falta de soporte y conserva diagnostico |
| `help`, `--help` | Sin requisito de plataforma | Sin requisito de plataforma | Sin requisito de plataforma |
| `check` | Comprobaciones existentes y nuevas | No exige backend | No exige backend |

En `bin/dotfiles`, el preflight sigue al parser y a la proteccion de root;
precede a la carga de enlaces, el bloqueo del estado, la migracion, la escritura
de `pending_commit`, el `fetch` de `update` y cualquier modulo.
Las ayudas no requieren deteccion. `doctor` informa errores de deteccion como
pendientes y continua; no exige APT ni la arquitectura de los binarios core.

`install`/`update` admiten x86_64 y ARM64 (`aarch64` o `arm64`), conforme a los
artefactos existentes. Comprueban `apt-get`, `dpkg-query`, Git, flock y utilidades
basicas del bootstrap; como usuario normal requieren sudo disponible.
`--change-shell` comprueba chsh antes de escribir estado, sin ejecutarlo en el
preflight. La instalacion real de paquetes puede solicitar privilegios despues.

`link` solo exige las utilidades de rutas, enlaces y respaldos que utiliza,
incluido flock para compartir el bloqueo de C3, GNU tar y sha256sum.
No requiere Git, APT, Pacman, sudo ni una arquitectura de los binarios core.
Conserva la validacion de todos los destinos y los respaldos hermanos.
C3 registra los objetos afectados en el indice local, sin crear install.state.
Ver [propiedad y recuperacion](RECOVERY.md).

El preflight no requiere Neovim, Zsh, curl, GCC, Python, Node ni simuladores:
su instalacion corresponde a los modulos. Tampoco valida conectividad,
credenciales sudo, disponibilidad remota ni toda la ejecucion futura. El estado
pendiente y la recuperacion existentes siguen cubriendo fallos posteriores.

El esquema de estado sigue en 4; no cambian flags, seleccion de opcionales,
`--migrate-state`, `--change-shell` ni versiones fijadas. Docker reutiliza la
deteccion central y conserva la prioridad de `UBUNTU_CODENAME` en Ubuntu.

## Plan de instalacion (C1)

```bash
bash bin/dotfiles plan
bash bin/dotfiles plan --with-avr --with-ssh
```

Plan representa una instalacion de la revision local, no un update remoto.
Admite las opciones de install, incluidas --change-shell y --migrate-state
como previsualizacion; no ejecuta ninguna de esas operaciones. Los flags y
selecciones persistentes se combinan con el mismo manifiesto central.
Los estados 1 a 4 se leen sin migrarlos ni reiniciar selecciones invalidas.
Desde C2 el tipo gnome del manifiesto queda reservado para Desktop, excluido
de la seleccion Core sin importar la sesion. Plan informa la capacidad
grafica independiente y el valor historico de gnome por separado, sin
comprobar GSettings, GNOME Shell, Wayland o el bus grafico. El perfil grafico
no esta implementado. El alias --with-gnome se acepta con un aviso sin
activar modulos ni modificar el estado.

El informe indica distribucion, codename, arquitectura, gestor, rama, HEAD,
limpieza y upstream local; modulos obligatorios/opcionales/dependencias,
proveedores/paquetes y comandos, versiones de paquetes, restricciones
conocidas y destinos. No ejecuta las herramientas encontradas para consultar su
version: asocia metadatos nativos a una ruta registrada por el gestor cuando
puede hacerlo. Versiones de binarios externos y bibliotecas no comprobables se
marcan como desconocidas; una version de paquete no prueba los bytes instalados.

- **OK:** comprobacion concreta satisfecha (por ejemplo, enlace correcto o
  existencia de un comando), no certificacion funcional.
- **PREVISTO:** falta algo que se preve resolver al instalar, o se preve respaldar
  un destino existente. No afirma que una descarga o instalacion vaya a funcionar.
- **AVISO:** incertidumbre, incompatibilidad condicional o efecto previsto que
  necesita revision. Resolver los avisos relevantes antes de instalar.
- **BLOQUEO:** requisito conocido no satisfecho; revisar la causa indicada.
- **INFO:** inventario y contexto.

El dictamen agrega comprobaciones y devuelve 1 si hay bloqueos, 0 si no hay
bloqueos comprobados (puede haber avisos). Un error fatal de interpretacion
del manifiesto tambien devuelve error. Plan no obtiene informacion de GitHub,
no ejecuta fetch/pull ni refresca el indice Git: usa consultas con
`GIT_OPTIONAL_LOCKS=0`, `GIT_NO_LAZY_FETCH=1` y fsmonitor desactivado.
Git 2.43 de Noble no reconoce GIT_NO_LAZY_FETCH. Por ello, antes de cualquier
consulta de objetos, se comprueba la configuracion Git y se rechaza un clon
parcial (extensions.partialClone o remote promisor activo). Usa un clon
completo; plan no intenta descargar los objetos faltantes.
No crea estado, lock, cache, enlaces, respaldos, ni solicita sudo. El usuario
normal debe tener sudo disponible para el futuro install (no se prueba su clave
ni autorizacion). Plan no descarga ni carga la configuracion de Neovim/Zsh.
La falta de un perfil grafico, GSettings o una sesion grafica no es un bloqueo
ni un fallo de doctor Core. No se consulta la disponibilidad grafica en Core.

Los requisitos de plataforma, seleccion, historial, rutas y ABI se comparten
con el preflight efectivo. Install/update comprueban los bloqueos conocidos
antes de crear el lock, escribir estado, instalar o sincronizar Git. La
validacion de enlaces conserva la proteccion existente y verifica los padres,
el propietario de un destino a reemplazar y su tipo. Se comprueban HOME,
XDG_CONFIG_HOME, XDG_DATA_HOME, XDG_STATE_HOME y XDG_CACHE_HOME (rutas
absolutas/ancestros utilizables), y el estado/lock existentes. El inventario
auxiliar no prueba la propiedad logica ni la integridad de objetos externos;
C4 registra sus propios activadores y recibos sin adoptar los anteriores.
Plan no recorre el
contenido de proyectos, no crea pruebas de escritura y no adquiere un lock;
no garantiza que el sistema permanezca igual entre plan e install. La
validacion de un candidato remoto antes de FF se realiza en update con un
archivo aislado y preflight, segun el contrato de C3 en
[propiedad y recuperacion](RECOVERY.md). Plan no consulta remotamente ese
candidato. Informa el indice, conflictos de propiedad y claves globales Git
sin adquirir bloqueo ni modificar el estado.

### Noble y compatibilidad ABI

La evidencia estatica de Fase B para los artefactos concretos x86_64 es:

| Herramienta | Objetivo existente | Minimo | ABI observada |
|---|---|---|---|
| Neovim | v0.12.5 | 0.12.0 | GLIBC_2.34 |
| Kitty | 0.49.1 | 0.49.1 | GLIBC_2.35 y GLIBCXX_3.4.29 (archivo de release) |
| Tree-sitter CLI | v0.27.0 | 0.26.1 | GLIBC_2.39 |

Plan obtiene glibc con `getconf GNU_LIBC_VERSION` si esta disponible.
Noble tiene glibc 2.39 documentalmente; falta comprobarla y probar bibliotecas
y herramientas en una instalacion Noble real. No extrapolar estos requisitos
a otros pines ni a ARM64. No se modifica ningun proveedor o version de herramienta.

El CLI Tree-sitter x86_64 fijado es incompatible con glibc 2.36 de Bookworm.
Si el artefacto es necesario (comando ausente o version nativa registrada
insuficiente), preflight bloquea antes de instalar. Un ejecutable existente
con version desconocida produce aviso de incompatibilidad del fallback:
podria evitar la descarga si satisface el requisito; hay que verificarlo,
no se certifica el proveedor. Trixie no tiene ese bloqueo por glibc 2.41.
No instalar glibc ajena ni bajar la version; resolver un proveedor compatible
en una fase autorizada. Kitty usa ahora el archivo oficial verificado de
la version fijada; ver [artefactos](ARTIFACTS.md) para el contrato C4.
Node requiere >= 14.0.0; una version de paquete instalada asociada al comando
que no cumpla bloquea install, que conserva paquetes instalados. Update
puede reconciliar dependencias con el mismo backend.

### Diagnostico en Workstation

Ejecutar como usuario normal, sin actualizar indices ni paquetes, si se
necesita contrastar el inventario Noble (no son pasos de instalacion):

```bash
cat /etc/os-release
uname -m
getconf GNU_LIBC_VERSION
command -v git apt-get dpkg-query apt-cache sudo
apt-cache -o Dir::Cache::pkgcache= -o Dir::Cache::srcpkgcache= policy \
  neovim kitty tree-sitter-cli nodejs ghdl gtkwave iverilog clangd \
  clang-format build-essential python3 python3-venv libstdc++6
dpkg-query -W -f='${Status}\t${Version}\n' -- \
  git nodejs ghdl python3 libc6 libstdc++6
```

Un paquete sin candidato local puede deberse a indices ausentes, incompletos,
repositorios no habilitados o inaccesibles. Varias dependencias de Noble
pertenecen a Universe. Habilitar repositorios, reparar APT o preparar Git
antes de clonar corresponde a Workstation. No se afirma ausencia remota ni
se ejecuta apt-get update en plan. No compartir credenciales ni salidas con
informacion personal innecesaria.

Arch sigue bloqueado por GHDL obligatorio, incluso si existe un ejecutable
ghdl local. Plan puede informar los proveedores nativos locales y los modulos
pendientes (tambien RISC-V y Docker cuando se seleccionan), sin intentar
instalarlos ni sincronizar las bases de Pacman.

## Pruebas reproducibles

```bash
python3 tests/platform.py
python3 tests/install.py
bash bin/dotfiles check
git diff --check
```

`check` incorpora las pruebas nuevas y conserva las anteriores. ShellCheck,
Zsh y Neovim deben estar disponibles para ejecutar sus comprobaciones;
un aviso de omision no equivale a una prueba superada.

Las pruebas de plataforma usan archivos y repositorios temporales. La
inyeccion se realiza mediante parametros de la biblioteca y sustitucion de
rutas exclusivamente en copias de prueba. La CLI de produccion no acepta
variables de entorno ni flags para reemplazar os-release o sus resultados.

Se cubren Arch, Ubuntu, Debian, derivadas, archivos ausentes/invalidos,
precedencia del archivo principal, escapes sin ejecucion, arquitecturas,
repeticion y requisitos minimos. Los rechazos comparan contenido, enlaces,
permisos y fechas de modificacion de la copia completa, incluida `.git`.
Los sustitutos registran cualquier llamada inesperada a gestores, Git,
privilegios o comandos de escritura.

Las regresiones de instalacion fijan datos Ubuntu o Debian en sus copias y
usan sustitutos APT/modulos. Comprueban ambos flujos de actualizacion,
persistencia de opcionales, esquemas antiguos, interrupcion y reanudacion,
deduplicacion, diagnostico y Docker con las dos distribuciones.
No sustituyen una instalacion real ni certifican paquetes disponibles.

## Limites y siguiente fase

El backend Pacman y las equivalencias Arch estan implementados y probados con
simulaciones; consulta [gestion de paquetes](PACKAGES.md). No hay proveedor
GHDL aprobado y validado. Neovim, toolchains, shell, temas y almacenamiento
conservan su configuracion.

Antes de habilitar Core en Arch se debe resolver GHDL y validar todos los
modulos/proveedores seleccionados antes de escribir estado o crear enlaces.
Faltan pruebas de instalacion/repeticion/recuperacion y herramientas reales.
Docker y RISC-V conservan sus bloqueos por adaptacion pendiente. La politica
Pacman deja el mantenimiento completo al usuario y solo solicita faltantes.
No se resuelve esta espera ejecutando APT en Arch ni introduciendo
actualizaciones parciales con Pacman.
