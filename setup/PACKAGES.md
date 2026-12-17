# Gestión de paquetes con APT

Core utiliza APT en Ubuntu 24.04 LTS. `setup/modules.conf` declara los
paquetes nativos y `lib/packages/apt.sh` implementa su instalación.
`lib/packages.sh` resuelve los módulos y los candidatos locales.
Los artefactos gestionados en C4 mantienen sus propios recibos y hashes.

- `apt_install` instala nombres de paquetes APT.
- `apt_install_module` resuelve los paquetes de un módulo del manifiesto.
- `plan` consulta `dpkg-query` y `apt-cache policy` con las cachés en
  disco desactivadas. Un índice incompleto se informa como desconocido.
- `install` conserva paquetes ya satisfechos. `update` reconcilia los
  declarados. En una ejecución se comparte el refresco del índice y se
  deduplican las solicitudes. Los errores de APT se propagan.

Los adaptadores de VS Code y Zen declaran las bibliotecas `t64` de Noble.
`tests/packages.py` cubre la idempotencia, los fallos del gestor y el
rechazo de distribuciones no soportadas.
