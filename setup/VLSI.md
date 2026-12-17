# V0 — GUTS Dotfiles: Open Source Digital VLSI Development Environment

> Registro histórico. La plataforma vigente y los pasos de instalación se
> describen en [PLATFORM.md](PLATFORM.md).

**Consulta:** 29 de noviembre de 2026. **Estado:** investigación y validación preliminar, no instalador. Noble 24.04.5 LTS x86_64 es la referencia. Debian 12/13 y Arch son objetivos de compatibilidad, no certificaciones. Docker sigue opcional. Ninguna versión actual del editor se cambia.

## 1. Arquitectura objetivo (no implementada)

~~~text
GUTS Dotfiles
├── Core
│   ├── Development Environment
│   │   ├── Zsh, Kitty, Tmux, Neovim, VS Code
│   │   └── Git / GitHub CLI, Serie, Btop, Fastfetch, Zen Browser
│   ├── Programming: C/C++, Python
│   └── Digital VLSI
│       ├── HDL Development
│       ├── Formal Verification
│       ├── Logic Synthesis
│       ├── Physical Design
│       ├── Physical Verification
│       └── Technology: GF180MCU, SKY130
├── Optional: RISC-V, AVR, ARM, Docker, Apache, SSH
└── Desktop: GNOME + Wayland / GUTS Mocha
~~~

Todos los componentes necesarios para RTL-to-GDSII serán obligatorios en Core; no habrá flags --with-asic ni --with-vlsi. Sangría futura de dos espacios, a implementar en la ampliación del entorno, no en C5/V0. Esta es una arquitectura objetivo: no afirma que Tmux, VS Code, Zen Browser, EDA o PDK ya se instalen.

### Principio de proveedores

- Conservar la fachada nativa para el HDL interactivo actual. No instalar un segundo Yosys/ABC/solver global si se adopta OSS CAD Suite para formal y síntesis. La suite contiene herramientas repetidas físicamente; esa duplicación es propia del artefacto intacto, no una segunda activación global.
- Un proveedor autocontenido, exacto y verificado para formal/síntesis, y un proveedor OpenROAD/ORFS coherente con sus submódulos para implementación física. No mezclar bibliotecas compartidas entre ambos. Preferir wrappers por función con entorno limitado a cada proceso; no añadir globalmente el PATH completo de la suite ni LD_LIBRARY_PATH, PYTHONPATH, PDK, PDK_ROOT.
- Workstation administra /opt/eda/, /opt/pdk/, /opt/fpga/, /opt/sdk/ y /opt/toolchains/. Propuesta de contratos futuros: /opt/eda/oss-cad-suite/<revision>, /opt/eda/openroad/<revision>, /opt/eda/orfs/<revision>, /opt/pdk/ciel/<familia>/<revision>. Acordar propietarios y permisos con Workstation antes de escribir. No se crearon esas rutas en V0.
- ORFS tendrá un entorno Python aislado con el lock de su revisión; Ciel tendrá otro entorno si las dependencias divergen. El gestor de PDK administra datos locales, no credenciales ni un estado global de preferencias.
- Seleccionar GF180MCU primero, SKY130 segundo, ambos obligatorios en el futuro Core. No mezclar bibliotecas/LEF/GDS/esquinas de revisiones distintas.

## 2. Matriz de proveedores: HDL

**Claves:** APT = paquete oficial firmado de la distribución (Release/InRelease → índices → hash del .deb; versión exacta local pendiente de Workstation). Pacman = paquete oficial con firmas de la distribución, nunca actualización parcial. OSS-1 = artefacto común verificado de la sección 3; sus herramientas no tienen descargas independientes. Los tamaños descomprimidos de artefactos individuales de esta tabla son observaciones del espacio de prueba, no requisitos de todo el flujo.

| Herramienta / responsabilidad | Candidato y URL oficial | Arquitectura, integridad y tamaño | Licencia y dependencias | Evidencia / decisión |
| --- | --- | --- | --- | --- |
| Icarus Verilog + vvp: simulación RTL/GLS | APT Noble 12.0-2build2; [Icarus](https://github.com/steveicarus/iverilog); OSS-1 14.0 devel, a2f4a3ac1bb7b63722787c93db3ecf60b2ea52ec | Nativo amd64/arm64 y otros; OSS-1 x64, arm64 documental; tamaño nativo en tabla inferior | GPL v2 (licencia del bundle); runtime C/C++ y dependencias nativas o incluidas | Mantener proveedor nativo interactivo. RTL y GLS genérico pasan con iverilog y vvp del mismo OSS-1. No mezclar compilador/runtime de versiones distintas. |
| Verilator: lint y simulación rápida | Noble 5.020-1; [Verilator](https://github.com/verilator/verilator); OSS-1 5.055 devel, 664f8840ee9f3f3f7f9e1173647231f11b03c36b | Nativo amd64/arm64 y otros; OSS-1 x64/arm64, hash común | LGPL v3 / Artistic 2.0 según upstream; C++/make para compilación del modelo, C++20 si se usa timing | Lint real con OSS-1. Preferir reutilización de su Verilator o paquete nativo si se justifica; no se compiló modelo C++ ni se probó SDF. |
| GHDL: análisis, elaboración y simulación VHDL | Noble 4.1.0+dfsg-0ubuntu2.1, mcode; [GHDL](https://github.com/ghdl/ghdl); OSS-1 7.0.0-dev LLVM 21.1.8, caeeb5f29b98f34a96dab759246a8c478663e17f | APT amd64 y otros según paquete; OSS-1 Linux x64 únicamente para GHDL y plugin, hash común | GPL v2 (texto del bundle); mcode ligero nativo; LLVM/GNAT y libghdl del bundle para el plugin | Conservar mcode APT. GHDL LLVM del bundle supera VHDL-2008, VCD y síntesis plugin en Debian13. Arch sin paquete oficial exacto verificado: sigue bloqueado hasta prueba real en Arch y aprobación, no AUR automático. |
| Verible: lint, formato y LSP Verilog/SV | [v0.0-4296-g0f262651](https://github.com/chipsalliance/verible/releases/tag/v0.0-4296-g0f262651), coincide con editor | Linux static x86_64 17,584,945 B, SHA-256 8569defb891d2316067613ea00442af28a7a09d405d95b54c0c91f9942d26635; arm64 16,018,231 B, SHA-256 e4a70e9920b6a24ce35045d4c9457d7d9185efc3c534a35ff55ef0262578b4e0; x64 extraído 45 MiB aprox. | Apache-2.0; binario lint observado estático, ELF x64, nota Linux 3.2.0 | Descarga e integridad reales, versión y lint de SV pasa. GNOME no necesario. Proveedor futuro único compartido con Neovim; no duplicar en Mason. |
| GTKWave: visualizar formas de onda | APT Noble 3.3.116-1build2; [GTKWave](https://github.com/gtkwave/gtkwave); OSS-1 fuente e40ba7937336824f12f7db870ea36f6f090dd90d, licencia etiqueta 3.4.0 | Paquetes nativos varias arq; OSS-1 hash común | GPL v2+ y componentes MIT (ver licencias del bundle/paquete); GTK/stack gráfico para GUI | VCD real de RTL y VHDL, conversión VCD→FST con vcd2fst del bundle. No se abrió GUI ni se certificó visualización en Wayland; conservar GTKWave nativo. |
| VHDL LS: análisis de lenguaje | [rust_hdl v0.88.0](https://github.com/VHDL-LS/rust_hdl/releases/tag/v0.88.0), coincide con editor | Linux x86_64 musl ZIP 3,232,541 B, SHA-256 5cb90333e5f93e11d83d4f980b7c7ff204b11283c854efcafe2ff0b5cf41f7ec; GNU x64 3,102,114 B, SHA-256 8cba241c6df50c9d6d8c2bd7e8ddd592b15c54f5b7656c440265de25bc3335f3. No se observó artefacto Linux arm64 en esa release. Musl extraído 11 MiB aprox. | MPL-2.0; bibliotecas VHDL entregadas con el ZIP; ELF static PIE musl | SHA y versión reales; initialize LSP respondió capacidades. No se hizo sesión completa de editor ni resolución de proyecto complejo. Elegir musl y compartir con Mason después. |
| VSG: estilo/formato VHDL | [PyPI vsg 3.35.0](https://pypi.org/project/vsg/3.35.0/), pin actual | Wheel py3-none-any 1,057,530 B, SHA-256 dd87a7cc9b98b0d407ec0e22c20a947cfad5e5a36e55dfb98783eb8f89f3bba4; extraído 8.3 MiB aprox. | GPL v3; Python >=3.8, PyYAML >=5.1. Lock de dependencia pendiente | Runner real con wheel extraído (PyYAML 6.0.3 host), indent_only y verificación GHDL del código formateado; 110 reglas, 0 errores/avisos. Sin modificar configuración de Neovim; futura sangría de dos espacios se probará aparte. |

### Disponibilidad nativa observada, no instalaciones

Fuentes: páginas exactas de [Ubuntu Noble, electrónica amd64](https://packages.ubuntu.com/noble/amd64/electronics/), [Debian Bookworm](https://packages.debian.org/bookworm/), [Debian Trixie](https://packages.debian.org/trixie/), [Arch JSON](https://archlinux.org/packages/search/json/). APT y Pacman aplican sus cadenas de integridad; no se aprueba un .deb suelto ni una actualización parcial. Las versiones son referencias documentales consultadas; reconfirmar candidatos/índices reales en el equipo.

| Paquete | Noble amd64 | Bookworm amd64 | Trixie amd64 | Arch Extra x86_64 |
| --- | --- | --- | --- | --- |
| iverilog | 12.0-2build2 | 11.0-1.1+b1 | 12.0-2+b1 | 13.0-1 |
| verilator | 5.020-1 | 5.006-3 | 5.032-1+b2 | 5.054-1 |
| ghdl-mcode | 4.1.0+dfsg-0ubuntu2.1 | 2.0.0+dfsg-6.2+b2 | 5.0.1+dfsg-1+b1 | búsqueda ghdl sin resultado oficial |
| gtkwave | 3.3.116-1build2 | 3.3.118-0.1~deb12u1 | 3.3.121-1 | 3.3.128-1 |
| magic | 8.3.105+ds.1-1.1 | 8.3.105+ds.1-1.1 | no se pudo confirmar (página devolvió error) | búsqueda exacta sin resultado oficial |
| netgen-lvs | 1.5.133-1.2 | 1.5.133-1.2 | 1.5.133-1.2 | búsqueda exacta sin resultado oficial |
| klayout (app) | 0.28.15-1build5; updates 0.28.16-0ubuntu0.24.04.1 | 0.28.5-2 | 0.30.0-1+b1 | 0.30.14-1 |
| yosys (no elegido para formal) | 0.33-5build2 (no elegido) | 0.23-6 | 0.52-2 | 0.66-1 |

Tamaños del paquete individual (sin dependencias), comprimido/instalado en kB, datos páginas Debian y API Arch (Arch en bytes):

| Paquete | Bookworm kB | Trixie kB | Arch B |
| --- | ---: | ---: | ---: |
| iverilog | 1,976 / 6,857 | 1,998 / 7,022 | 2,205,094 / 6,755,892 |
| verilator | 6,495 / 28,850 | 7,388 / 33,161 | 8,801,901 / 35,632,324 |
| ghdl-mcode | 1,324 / 3,740 | 2,096 / 6,189 | N/D |
| gtkwave | 2,383 / 4,645 | 2,389 / 4,822 | 2,484,194 / 4,168,536 |
| magic | 1,605 / 5,139 | N/D | N/D |
| netgen-lvs | 218 / 666 | 218 / 666 | N/D |
| klayout | 36,534 / 197,133 | 39,670 / 215,341 | 39,484,042 / 183,484,042 |
| yosys | 3,171 / 13,599 | 6,080 / 25,753 | 28,491,382 / 121,292,473 |

No se obtuvieron tamaños amd64 de Noble por el acceso intermitente a las páginas de detalle; no se sustituyen por los de Debian. Los paquetes que no se elijan no se instalan además del bundle. No confundir netgen-lvs con el paquete netgen de mallado.

## 3. Formal y síntesis: proveedor común OSS-1

**Artefacto candidato:** [OSS CAD Suite 2026-11-29](https://github.com/YosysHQ/oss-cad-suite-build/releases/tag/2026-11-29). Se descargó y verificó el asset oficial `oss-cad-suite-linux-x64-20261129.tgz` de 754,861,160 B, SHA-256 `249d7688989f86a7bf19d16da637318c1014ff085381fd32720e7e278550b999` (digest API releases). 24,605 entradas; 2,536,155,941 bytes de archivos regulares, aproximadamente 2.5 GiB ocupados tras extracción. Se inspeccionó el árbol y se extrajo en un temporal con el filtro data de Python 3.12. Composición y licencias constan en share/manifest.json y license/LICENSE.*. ARM64 oficial: 692,185,538 B, digest `b5e7a9f8e9bbcf956a067a2989ce1c0b9c34c73137adcfc0e56257c729b37106`, no probado y sin GHDL/plugin Linux arm64 documentados. El proyecto de distribución usa ISC; sus componentes conservan licencias propias. Es un nightly identificable, no una release estable ni una compilación bit a bit; algunos binarios se identifican como devel/dirty/mod del proveedor.

El wrapper observado ejecuta el loader **incluido** (glibc 2.43 de Ubuntu), con --library-path propio y PATH interno del proceso; no reemplaza glibc de Debian13 (host real). No copiar sus bibliotecas a /usr/lib ni exportar globalmente variables. Pendiente probar todos los comandos en Noble y Arch, incluido kernel/GUI/ABI. Para Linux x64 probado en Debian13, los ejecutables de formal/síntesis funcionan juntos en una sola distribución autocontenida. No se promete compatibilidad íntegra Bookworm/Noble solo por el loader incluido.

| Herramienta / función | Versión observada y revisión | Proveedor oficial / licencia | Dependencias y evidencia |
| --- | --- | --- | --- |
| Yosys: síntesis RTL y mapeo | 0.71+140; 0aea618d495009f9b363f92191dcdf41623f55e0 | [YosysHQ/yosys](https://github.com/YosysHQ/yosys), ISC; OSS-1 | Incluye ABC y plugins compatibles de la misma suite. Sintetizó contador, escribió netlist, 10 celdas en pruebas equivalentes. Evitar segundo Yosys de APT/Pacman. |
| ABC: mapeo y optimización | ABC 1.01, fecha compilación 2026-11-28; no se obtuvo SHA independiente de ABC, artefacto OSS-1 fija bytes | [ABC](https://github.com/berkeley-abc/abc), licencia permisiva UC Berkeley incluida en LICENSE.yosys | yosys-abc integrado, síntesis real bajo Yosys. No combinar ABC nativo arbitrario. |
| SymbiYosys (sby): FPV | v0.71-7-gb21f778; b21f778333efc1e7c33fe22b56d43f87e4f759d4 | [YosysHQ/sby](https://github.com/YosysHQ/sby), licencia ISC/permisiva; OSS-1 | Python y yosys-smtbmc/solver incluidos; modo prove depth 12 con Z3, PASS. |
| EQY: LEC | v0.71-3-gd35005d; d35005d5a794d800484782baf840f8ccee88a649 | [YosysHQ/eqy](https://github.com/YosysHQ/eqy), licencia permisiva ISC-style; OSS-1 | Yosys + estrategia SAT incluida; RTL vs netlist genérico PASS. |
| Z3: solver SMT principal | 4.15.5; 76182c7e663d68e8a29eda36442cded9c5eabec1 | [Z3Prover/z3](https://github.com/Z3Prover/z3), MIT; OSS-1 | Versión y prueba SBY real pasan. Boolector 3.2.4 y Bitwuzla 0.9.1 también incluidos, únicamente identificación, sin aprobar motores alternativos. |
| Slang + plugin Yosys: frontend SystemVerilog | slang 12.1.0+42710c788; plugin/sv-elab 35b689f58d20de64b2ea5a933e1f48d1383de104 | [Slang](https://github.com/MikePopoloski/slang), MIT; [yosys-slang](https://github.com/povik/yosys-slang), ISC; OSS-1 | read_slang y synth de RTL SystemVerilog reales. El plugin está vinculado al ABI de Yosys del bundle. |
| Plugin GHDL para Yosys: frontend VHDL | c21051d6e5a18b70d0ef7ce398758d7fbec5068e | [ghdl-yosys-plugin](https://github.com/ghdl/ghdl-yosys-plugin), GPL v3; OSS-1 | Yosys -m ghdl y análisis/síntesis VHDL-2008 reales. Requiere libghdl/LLVM compatible del bundle; GHDL mcode de APT no es reemplazo del plugin. |

Todos los renglones de OSS-1 comparten la arquitectura, tamaño, digest, ABI y compatibilidad de la distribución anteriores; no sumar esos tamaños por ejecutable. Las licencias y revisiones de fuente se consultaron dentro del artefacto verificado, no se infirieron solo del nombre de un binario.

## 4. Implementación y verificación física

| Herramienta / responsabilidad | Candidato, procedencia y licencia | Integridad, ABI, dependencias, dimensiones | Dictamen |
| --- | --- | --- | --- |
| ORFS, flujo RTL-to-GDSII | [ORFS](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/tree/8ba54e723175036fbe1a3541c7a1141cfc4f83b9), commit 8ba54e723175036fbe1a3541c7a1141cfc4f83b9. BSD 3-Clause para scripts, licencias separadas de plataformas/tools | Git SHA; submódulos OpenROAD 93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b y fork Yosys a5af9d690a43744bf6b2cc3dea2717c16b54621c (release 0.68). Lock Python con hashes, incluye klayout 0.30.13, numpy, pandas, PyYAML y otros. Make, shell, Python y ejecutables EDA; .bazelversion ORFS 8.6.0. Tamaño/checkout completo no medido | Flujo principal propuesto; no se ejecutó flow completo ni se instaló. SHA y correspondencia de submódulos comprobados. |
| OpenROAD: floorplan, placement, CTS, routing | [OpenROAD](https://github.com/The-OpenROAD-Project/OpenROAD/tree/93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b) SHA anterior, BSD-3-Clause. [Prebuilt oficial referenciado](https://openroad-flow-scripts.readthedocs.io/en/latest/user/BuildWithPrebuilt.html) | VaultLink ofrece .deb amd64 para Ubuntu 24.04 y 26.04; la consulta no expuso SHA-256 ni binario correspondiente a este commit. No se descargó ni aprobó. Fuente exacta verificable; **Bazel 9.3.2**, CMake retirado 1 nov 2026 en esta revisión; Bazelisk, dependencias del sistema y toolchain descargable, requieren evaluación de recursos e integridad. ABI/tamaño de binarios N/D | BLOQUEO para implementación física real. No usar prebuilt desconocido ni ejecutar DependencyInstaller/Workstation. Buscar paquete Noble con SHA/version exactos o aprobar compilación aislada de la revisión; Debian/Arch pendientes de compatibilidad. |
| OpenSTA integrado: STA | [OpenSTA](https://github.com/The-OpenROAD-Project/OpenSTA/tree/39f9dec68a07d658b38d7d99a493479e077c1c30) gitlink 39f9dec68a07d658b38d7d99a493479e077c1c30 dentro de OpenROAD, GPL v3 | Integrado en el binario, no se descarga STA separado; Tcl, Liberty, SDC, SPEF/RC del PDK. Tamaño/ABI del proveedor OpenROAD pendiente | No evaluar un segundo sta global como intercambiable. STA real pendiente hasta OpenROAD y bibliotecas. |
| KLayout Python: GDS/DRC/LVS ORFS | [KLayout 0.30.13](https://pypi.org/project/klayout/0.30.13/) coincide con lock ORFS; GPL-3.0-or-later | cp312 manylinux_2_27/2_28 x86_64, 27,646,965 B, SHA-256 4ab32d9e6191f07cd1ebe00f0eed293082fe931ace1493935be39f7cfd1cd7f1 (PyPI Y lock ORFS); extraído 198 MiB aprox. Wheels cp311/312/313 x86_64 y aarch64 observados. Requiere Python compatible y glibc del tag | SHA verificado y prueba real import, escritura/lectura GDS, regla geométrica sintética. No instala pip ni usa PYTHONPATH global; pendiente ejecución de decks PDK. |
| KLayout app: visor/abierto de layout y Ruby decks | [KLayout](https://www.klayout.de/), paquete nativo según tabla; GPL-3.0-or-later | Qt/Ruby/Python según paquete; firmas APT/Pacman; tamaños tabla nativa. No equivale al módulo Python 0.30.13 | App nativa candidata para visualización, no sustituye rueda de ORFS. GUI/Ruby DRC no probados. |
| Magic: DRC y extracción | Noble 8.3.105+ds.1-1.1, alternativa [Magic 8.3.706](https://github.com/rtimothyedwards/magic/tree/1d42dfcdf6cd91df7a59198477324c2ca78ba439), commit 1d42dfcdf6cd91df7a59198477324c2ca78ba439, licencia permisiva UC Regents | Ciel README de la versión 3.3 recomienda 8.3.706 para construir PDK, no garantiza mínimo runtime. APT antiguo; Tcl/Tk/X11, tecnología y deck de variante, compilación fuente si no satisface. SHA Git exacto, sin artefacto binario aprobado. Tamaños nativos de Bookworm en tabla | Comparar tech/DRC/extracción reales antes de aprobar versión. Arch sin paquete exacto oficial por consulta; Debian Trixie N/D. No AUR ni build administrativo. |
| Netgen para LVS: comparación netlists | APT netgen-lvs 1.5.133-1.2; candidato [Netgen 1.5.334](https://github.com/rtimothyedwards/netgen/tree/676cca3747e60f730557f7037675ec7909770a9e), SHA 676cca3747e60f730557f7037675ec7909770a9e; archivo Copying GPL v1 (revisar encabezados al redistribuir) | Tcl/Tk para setup LVS, netlists SPICE/CDL y scripts PDK; APT firmado o fuente Git exacta; ABI/build/tamaño de fuente instalada pendiente. Arch sin netgen-lvs oficial en búsqueda | No probado con PDK. Confirmar ejecutable y nombre real de paquete, no netgen de mallas. Candidato fuente si el nativo resulta incompatible. |

### Compatibilidad ORFS ↔ Yosys/ABC/Slang

La documentación del flujo admite un ejecutable Yosys externo mediante YOSYS_EXE y OpenROAD mediante OPENROAD_EXE, y comprueba slang_version. OSS-1 supera esa consulta y la síntesis Slang; sin embargo su Yosys 0.71+140 **no es** el commit 0.68 del gitlink de ORFS. La interfaz es plausible, no se ha demostrado compatibilidad de scripts/mapeo de bibliotecas. Priorizar probar el contador con YOSYS_EXE apuntando al wrapper íntegro de OSS-1, sin PATH global ni mezclar libghdl/ABC. Si el flujo exige el fork, construir/utilizar su versión exacta como proveedor ORFS aislado y no exponer un segundo yosys global. No congelar esa selección hasta prueba completa. Fuentes: [BuildWithPrebuilt](https://openroad-flow-scripts.readthedocs.io/en/latest/user/BuildWithPrebuilt.html), [variables.mk de la revisión](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/blob/8ba54e723175036fbe1a3541c7a1141cfc4f83b9/flow/scripts/variables.mk), [build OpenROAD exacto](https://github.com/The-OpenROAD-Project/OpenROAD/blob/93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b/docs/user/Build.md).

## 5. Tecnología e integridad de PDK

| Herramienta/tecnología | Identidad y licencia | Integridad, arquitecturas y dependencias | Estado |
| --- | --- | --- | --- |
| Ciel | [Ciel 3.3.0](https://github.com/fossi-foundation/ciel/releases/tag/3.3.0), Apache-2.0 | Wheel py3-none-any 42,576 B, SHA-256 b4610b90d766d37b2eaa44c0fb67b348a8715f415b12a841a2596ce4b63c5a3c (GH/PyPI coinciden). Python >=3.8, click >=8,<8.5, httpx2 >=2,<3 en >=3.10, pcpp, PyYAML, rich, zstandard; lock transitivo pendiente | Candidato documental. No se instaló Ciel. Usar argumento --pdk-root por ejecución; no variables globales. |
| GF180MCU (primera tecnología) | [GF180MCU open PDK](https://github.com/fossi-foundation/gf180mcu-pdk); [open-pdks](https://github.com/fossi-foundation/open-pdks/tree/2fdf40d5736413bb321c31418462aefc17b919b8) commit 2fdf40d5736413bb321c31418462aefc17b919b8, 2026-11-20. Apache-2.0 de proyectos, dependencias/IP con licencias propias | [Assets Ciel GF180](https://github.com/fossi-foundation/ciel-releases/releases/tag/gf180mcu-2fdf40d5736413bb321c31418462aefc17b919b8). Datos de PDK no dependen de arch de CPU; herramientas sí. Release completa 685,663,467 B; subconjunto candidato ≈376 MB (tabla). Tamaño instalado no medido | Manifiesto y hashes oficiales identificados, NO descargado ni validado. Selección de variante pendiente de cruce físico ORFS. |
| SKY130 (segunda tecnología) | [SkyWater PDK](https://github.com/fossi-foundation/skywater-pdk); misma revisión open-pdks 2fdf40d5736413bb321c31418462aefc17b919b8. Apache-2.0, licencias por biblioteca | [Assets Ciel SKY130](https://github.com/fossi-foundation/ciel-releases/releases/tag/sky130-2fdf40d5736413bb321c31418462aefc17b919b8). Release completa 2,947,452,461 B; subconjunto candidato ≈264 MB (tabla). Datos independientes de arch; uncompressed N/D | Manifiesto y hashes identificados, NO descargado. Primera candidata sky130A + HD, integración ORFS pendiente. |

La fuente predeterminada de Ciel 3.3.0 es static-web. Se consultaron [manifest GF180](https://fossi-foundation.github.io/ciel-releases/gf180mcu/2fdf40d5736413bb321c31418462aefc17b919b8/manifest.json) y [manifest SKY130](https://fossi-foundation.github.io/ciel-releases/sky130/2fdf40d5736413bb321c31418462aefc17b919b8/manifest.json). Los manifest contienen URL y nombre, no hashes de assets. La inspección de source.py/manage.py de Ciel mostró que Asset no contiene digest; no afirmar que fijar un commit de open-pdks verifique bytes de prebuilt. Fijar también los digests de los assets, obtenidos de la API oficial de releases. Antes de usar Ciel para producir un PDK administrado, resolver mecanismo de pre-verificación y extracción acotada bajo staging, sin confiar únicamente en enable ni escribir /opt hasta aprobación.

Subconjuntos propuestos para primera prueba (no certifican que basten para todas las macros/diseños):

| Familia | Asset | Bytes | SHA-256 oficial |
| --- | --- | ---: | --- |
| GF180 | common.tar.zst | 170,754,352 | b8c0dc85e2908e04daf7e52317ed5575e02d1f9f2098e44d22ec19805d30aaed |
| GF180 | gf180mcu_fd_io.tar.zst | 25,289,759 | 53a19cb7a51cec0266c0f3b638c5be0f9a17c8e6991b5a67a1748293e17b326a |
| GF180 | gf180mcu_fd_pr.tar.zst | 51,032 | f5c5321f9c716b0cce60cd3be58f11ab2a7dc18a593ad11c014012c45d45838c |
| GF180 | gf180mcu_fd_sc_mcu9t5v0.tar.zst | 179,760,021 | b9bfbd045e3e3414041342cb9cae657e37625926b1e840cec36d85d157415033 |
| SKY130 | common.tar.zst | 6,601,468 | ed7ffcfa322504c868cc6c5478c9f3e6f3759264ec0ff850048e308134824e76 |
| SKY130 | sky130_fd_io.tar.zst | 116,474,414 | 1b9071a45932dec6f40ab2689f9a8811676260dff628833b4e1260ff0c4f8acd |
| SKY130 | sky130_fd_pr.tar.zst | 13,810,707 | 8fc30c528a319beb2bbd943a1773359c2abe16b34b0778541bf1f4a9c0c8743d |
| SKY130 | sky130_fd_sc_hd.tar.zst | 127,125,896 | e7a9c675fbd6c69106a8d2f7cfb10157aa72182ce3573486c5ece3fb15355341 |

### Correspondencia ORFS y tecnologías

- **GF180:** ORFS gf180 declara TRACK_OPTION=9t, POWER_OPTION=5v0, METAL_OPTION=5LM_1TM y KVALUE=9. Su Liberty por esquina: BC ff_n40C_5v50, WC ss_125C_4v50, TC tt_025C_5v00. En open-pdks exacto, variantes A: tres metales/top 3.0 µm; B: cuatro/1.1 µm; C: cinco/0.9 µm; D: cinco/1.1 µm. Ciel usa D por defecto. La tech LEF ORFS consultada declara Metal5 THICKNESS 0.99; no basta 5LM ni el nombre para inferir C o D. Proponer D como candidata para investigar y comparar con C; no aprobar mapeo. Deben cotejarse capas, espesores/reglas, LEF macro/celdas, GDS layer map, Liberty, voltajes, corners RC y nombres de celdas/pines, revisión de fuentes. ORFS usa plataformas vendorizadas en su propio commit, no necesariamente los mismos bins de Ciel.
- **SKY130:** ORFS sky130hd usa sky130_fd_sc_hd y Liberty TT 25 °C 1.80 V. Ciel default sky130A; sky130B añade opciones ReRAM; HD primero, HS no se mezcla. Cotejar tech LEF, stdcell Liberty, GDS, CDL y modelos de simulación con el PDK Ciel exacto. Las esquinas adicionales (SS/FF y RC) deben seleccionarse y comprobarse explícitamente; no asumir que todas están cubiertas por TT.
- **DRC/LVS:** ORFS exacto incluye KLAYOUT_DRC_FILE y KLAYOUT_LVS_FILE Python para sky130hd. La configuración gf180 consultada no declara dichos decks; el Makefile tiene ramas que informan "not supported on this platform". Un target que termina sin un deck ejecutado no es signoff. Para GF180 hace falta validar un deck real de la variante, Magic extracción/DRC y Netgen LVS con setup y netlist coincidentes, o un deck KLayout calificado. No se ejecutó DRC/LVS de ninguno de los PDK en V0. La prueba geométrica sintética de KLayout no es signoff. Ver [plataforma gf180](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/blob/8ba54e723175036fbe1a3541c7a1141cfc4f83b9/flow/platforms/gf180/config.mk), [sky130hd](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/blob/8ba54e723175036fbe1a3541c7a1141cfc4f83b9/flow/platforms/sky130hd/config.mk), [decks Python](https://openroad-flow-scripts.readthedocs.io/en/latest/user/KLayoutPythonDecks.html), [open-pdks GF180](https://github.com/fossi-foundation/open-pdks/blob/2fdf40d5736413bb321c31418462aefc17b919b8/gf180mcu/Makefile.in).
- **Magic y Netgen:** compatibilidad depende de versión, archivos tech y Tcl de setup concretos y extracción de dispositivos/pines. Debian/Noble nativos antiguos no quedan aprobados por disponibilidad; revisar versión contra el PDK seleccionado. Ejecutar casos positivo/negativo de DRC y LVS, verificar discrepancias reales, no solo código de salida.

## 6. Evidencia funcional V0

Entorno: Debian 13 x86_64, usuario normal, Python 3.12, aislamiento HOME/XDG temporales. Descargas verificadas y extracción de binarios/wheels fuera del repositorio, sin instalación de paquetes ni configuración del anfitrión. Los procesos de formal usan el PATH de la suite **solo durante la prueba**; no se modificó el shell. KLayout/VSG se importaron desde ruedas extraídas mediante PYTHONPATH acotado al proceso, no pip global. No se creó ningún proyecto ASIC dentro del repo.

| Prueba | Comandos o método resumido | Resultado |
| --- | --- | --- |
| Icarus + vvp RTL | -g2012; contador síncrono 4 bits reset/enable; testbench con scoreboard y fatal si difiere | rc=0, COUNTER PASS (24 iteraciones). VCD. |
| Verilator | --lint-only --top-module counter | rc=0. |
| Yosys + ABC | read_verilog; synth -top counter; stat; write_verilog -noattr mapped.v | rc=0; mapeo genérico, no celdas PDK. |
| GLS funcional | compilar mapped.v con el mismo testbench Icarus/vvp | rc=0, COUNTER PASS, VCD. |
| FPV | SBY mode prove, depth 12, smtbmc z3, propiedades reset/enable/retención con past_valid | PASS, inducción y basecase. |
| LEC | EQY gold RTL, gate netlist sintetizado, estrategia SAT depth 12 | PASS; equivalencia demostrada para diseño de prueba. |
| Slang | yosys -m slang; read_slang top SystemVerilog; synth | rc=0, 10 celdas. |
| GHDL LLVM | -a, -e, -r --std=08 --assert-level=error --vcd | rc=0, COUNTER VHDL PASS, 230 ns. |
| Plugin GHDL/Yosys | yosys -m ghdl; ghdl --std=08 counter_vhdl.vhd -e counter_vhdl; synth | rc=0, 10 celdas. |
| Forma de onda | vcd2fst rtl.vcd rtl.fst | rc=0; FST no vacío (681 B). No GUI. |
| Verible | versión exacta y verible-verilog-lint counter_sv.sv | rc=0, versión v0.0-4296-g0f262651. |
| VHDL LS | --version; handshake JSON-RPC initialize local | v0.88.0; capacidades respondidas, proceso rc=0. No sesión completa LSP. |
| VSG | --style indent_only --fix sobre copia; verificar; analizar GHDL | VSG 3.35.0, 110 reglas, 0 errores/avisos; GHDL acepta el archivo (aviso por redefinir entidad de prueba). |
| KLayout Python | importar 0.30.13, escribir/leer GDS de rectángulo, comprobar bbox; Region.space_check en geometría artificial | PASS de GDS y detección de separación inferior al umbral sintético. Sin PDK, no LVS. |

Los 14 pasos del script de OSS-1 (incluyendo análisis/elaboración separados y compilaciones) terminaron rc=0, más las evaluaciones individuales indicadas. No se midió RSS máxima porque /usr/bin/time no estaba disponible; no inventar mediciones. Evidencia de funcionamiento pequeño, **no de capacidad industrial**.

### Simulación temporal

La GLS comprobada es funcional de netlist genérica, sin Liberty/Verilog de celdas de tecnología ni SDF. Icarus expone -gspecify y opciones de backannotation, pero su cobertura de controles/timing checks tiene límites según versión. Verilator --timing no implica soporte completo de specify/SDF. Para la siguiente fase, validar modelos de celdas, delays, tiempos/precisión, setup/hold y advertencias de anotación de SDF; dejar STA de OpenSTA como evaluación temporal independiente. Fuentes: [flags Icarus](https://steveicarus.github.io/iverilog/usage/command_line_flags.html), [VVP/SDF](https://steveicarus.github.io/iverilog/usage/vvp_flags.html), [Verilator lenguajes](https://verilator.org/guide/latest/languages.html).

## 7. Recursos, portabilidad y condiciones de aceptación siguientes

El bundle y artefactos individuales observados ocupan ≈2.8 GiB extraídos; reservar además ≈0.8 GB de descargas y los PDK. Selección parcial de PDK candidata ≈0.64 GB comprimida; completa ≈3.63 GB comprimida, sin incluir expansión, generaciones, OpenROAD y ORFS. Presupuesto inicial conservador **20–30 GB libres como estimación de planificación**, no como medición del flujo completo; construcción Bazel/PDK y diseños grandes podrían requerir mucho más. Con 8 GB RAM empezar bloque de validación con 1–2 hilos de OpenROAD, medir picos de RAM/disco/tiempo, limitar paralelismo y no alterar swap/ZRAM. Evitar compilar PDK desde código fuente en la laptop si existe build verificado.

Compatibilidad: Debian13 real sólo las pruebas pequeñas anteriores; Noble x86_64 compatible documentalmente con muchos artefactos (KLayout manylinux y estáticos) pero falta prueba real, y Arch requiere aprobación del proveedor GHDL. Debian12 tiene además bloqueo C1 de Tree-sitter CLI 0.27.0 x86_64 con glibc 2.36; V0 no lo modifica. No se certifica el ecosistema completo en ARM64, en particular GHDL/plugin Linux y VHDL LS musl de este pin.

### Intervención propuesta, requiere aprobación

1. Validar Core Foundation en Noble real: dotfiles plan, instalación limpia/repetición, doctor, recuperación C3/C4 y Mason.
2. Resolver **gate de proveedor OpenROAD**: obtener prebuilt Noble con procedencia, SHA exacto y versión compatible con ORFS; o aprobar construcción reproducible aislada con Bazel/dependencias y revisión del lock, sin Docker obligatorio. Aprobar Workstation para rutas /opt cuando corresponda.
3. Resolver integridad del PDK: descargar subconjuntos fijados, cotejar GF180 C/D, ORFS y Ciel, Magic y Netgen actuales; recuperar deck real GF180, verificar SKY130HD. Si una variante no coincide, bloquear signoff y ajustar plataforma explícitamente en una intervención posterior.
4. Añadir módulos VLSI obligatorios, wrappers acotados y catálogos de plataforma; eliminar activaciones duplicadas de Mason SOLO bajo la futura intervención. Mantener flags existentes; no agregar --with-vlsi/--with-asic. No hacer aún integración Neovim, templates, ricing o ampliación del entorno.
5. Ejecutar contador extremo a extremo en GF180 y luego SKY130, incluyendo pruebas positivas/negativas de FPV/LEC, GLS, STA, DRC y LVS, reportes y GDSII. No declarar cierre técnico hasta obtener evidencia funcional con cada tecnología.

## 8. Estructura futura de proyectos

~~~text
VLSI-Project/
├── ASIC/
│   ├── constraints/
│   ├── formal/
│   │   ├── fpv/
│   │   └── lec/
│   ├── synthesis/
│   ├── gate_level/
│   ├── physical_design/
│   ├── signoff/
│   ├── build/
│   ├── technology.mk
│   ├── rtl_files.txt
│   └── Makefile
├── C0DE/
├── ISE/
├── RTL/
└── SIM/
~~~

Makefile futuro: objetivos independientes lint, sim, fpv, synth, lec, gls, floorplan, placement, cts, routing, sta, drc, lvs y gdsii. technology.mk identifica familia/revisión/variante/biblioteca/esquinas, sin rutas personales absolutas ni datos PDK en Git. ORFS es el flujo físico. El contador síncrono es primer diseño integral de validación, no se publican sus plantillas ahora.

**Dictamen V0:** formal/síntesis/HDL con OSS-1 validados preliminarmente en Debian13; proveedores individuales Verible, VHDL LS, VSG y KLayout Python comprobados en alcance pequeño. ORFS/OpenROAD/PDK/Magic/Netgen son candidatos documentales, con bloqueo concreto de integridad de prebuilt OpenROAD, compatibilidad tecnológica y validación real de DRC/LVS. No se habilita un módulo VLSI ni se levanta el bloqueo GHDL de Arch. No se modifica Workstation. La siguiente intervención requiere aprobación.

## V0.1 — Proveedor OpenROAD y Noble (29 de noviembre de 2026)

Se mantiene la combinación candidata de V0: ORFS
`8ba54e723175036fbe1a3541c7a1141cfc4f83b9`, OpenROAD
`93e80ffb10e39dc3ab0a8aca889c84f5a0ba8e3b`, OpenSTA
`39f9dec68a07d658b38d7d99a493479e077c1c30` y OSS-1. Docker no es
obligatorio. No se ha instalado ningún módulo EDA definitivo.

**Procedencia:** se consultó el [índice oficial antiguo de Precision
Innovations](https://github.com/Precision-Innovations/OpenROAD/releases):
26Q1 remite a VaultLink sin assets; la release 2024-12-14 tiene Debian 11
y Ubuntu 20.04/22.04, sin digest de asset ni binario Noble. VaultLink
sigue sin proporcionar un digest verificable vinculado al SHA requerido.
No se sustituyó por una release antigua.

**Ruta fuente seleccionada:** checkout Git exacto de OpenROAD y submódulo
OpenSTA comprobados. El archivo MODULE.bazel.lock de esa revisión tiene
SHA-256 `4f90db4ebd892c01a3f39ace7542ba49306908420c08d040b13c3d5ae34e009b`.
Se descargó [Bazel 9.3.2 linux-x86_64](https://github.com/bazelbuild/bazel/releases/tag/9.3.2)
(65,864,783 bytes; SHA-256 oficial
`2e14c55c298752d71e8a0bbd762665ffce5966c9ad00ec5d1a8b82a58e7bfa06`)
y se comprobó su versión en Noble. Se intentó construir el tar CLI con
dos trabajos, revisión estampada, lockfile estricto y sin caché remota
de compilación; todo en aislamiento de usuario y sin ejecutar el
DependencyInstaller administrativo. Primero falló la confianza TLS de
Java; con el almacén de CA confiable del entorno, y después la CA de Git
en el aislamiento (sin desactivar verificación TLS), se llegó a analizar
el target tarfile (108 paquetes cargados, 23 targets configurados
en la última evidencia observada). La continuación del intento fue
bloqueada por revisión de seguridad por posible telemetría externa.
No se afirma que se haya generado un binario. Requiere una VM Noble
con dependencias, conectividad auditada, telemetría controlada y más
tiempo/disco de compilación. El hash de fuentes no equivale al hash de
un paquete construido.

**OSS-1:** se verificó de nuevo el tar oficial de la tabla V0 y se
extrajo mediante el extractor endurecido C4.1 con límites explícitos
30,000 entradas y 4 GiB; resultado 2.5 GiB. Con Ubuntu Base 24.04.5
x86_64/glibc 2.39, HOME temporal y PATH solo del proceso (sin variables
globales) se ejecutaron Yosys 0.71+140 (`0aea618d4`), slang_version
12.1.0+42710c788, síntesis genérica de contador 4 bits con ABC
(10 celdas, netlist no vacío) y consulta de versión GHDL 7.0.0-dev LLVM.
La extracción y este smoke test pasaron. No hubo simulación física,
DRC/LVS, ejecución completa de ORFS ni levantamiento del bloqueo GHDL
nativo de Arch. El catálogo no activa OSS-1 todavía.

**Dictamen:** procedencia de la ruta fuente y OSS-1 en Noble reforzadas;
el gate de OpenROAD/ORFS RTL-to-GDSII **sigue abierto** hasta contar con
binario verificable y prueba del flujo sobre plataformas fijadas. No
equiparar disponibilidad de fuente con interoperabilidad.

## V1–V3 — proveedor integrado

Core declara un único módulo `oss-cad` (depende de base, CPP y HDL).
El artefacto OSS-1 se fija en artifacts.conf para x86_64 y se instala bajo
HOME/.local/opt/dotfiles-artifacts/oss-cad, con recibo, límites de C4.1 y
un único activador C3. ARM64 queda bloqueado por falta de validación
integral del plugin GHDL. No se escribe /opt ni se incluye un segundo
Yosys/ABC global. Los proveedores nativos de Icarus/GHDL/GTKWave y las
herramientas de edición Mason se conservan; para GLS/formal/síntesis
se usa exclusivamente el grupo del bundle.

`dotfiles eda <herramienta> [args]` invoca exclusivamente los wrappers
conocidos del bundle. PATH, loader y bibliotecas se limitan al proceso;
no se usa un proveedor de PATH externo. Doctor comprueba recibo, huella
y versiones/plugins. Plan no ejecuta el bundle. El comando no descarga.
La suite contiene Verilator, SBY, EQY, Z3, Yosys y ABC, plugins Slang
y GHDL, Icarus/vvp y vcd2fst. No se necesitan módulos duplicados.

Evidencia real en temporal Debian13 x86_64: SHA y extracción repetidos,
C3 registra active una vez, segunda activación reutiliza el artefacto.
`tests/vlsi-smoke.sh` verifica lint, contador síncrono, RTL/GLS,
FPV y LEC, Slang, GHDL y forma de onda; las mutaciones didácticas
son rechazadas por simulación, SBY y EQY. No certifica SDF ni signoff.

## V4 — datos PDK administrados

Dos módulos obligatorios, pdk-gf180 y pdk-sky130, usan ocho assets oficiales
de la revisión open-pdks 2fdf40d5736413bb321c31418462aefc17b919b8
(20 nov 2026), fijados individualmente en setup/pdk-assets.conf.
No se usa Ciel enable ni se instala un gestor global. El digest en
artifacts.conf identifica la lista canónica de cuatro assets de cada
familia (no es un digest upstream del tar combinado). Cada asset
comprueba SHA-256 oficial y tamaño antes de descomprimir. Se acota
zstd, se reutiliza el extractor C4.1 en un temporal por parte, se
rechazan solapamientos y variantes extrañas, y sólo se activa la
unión completa mediante el diario C3.

GF180 incluye A/B/C/D con datos comunes, IO, PR y 9t5v0; SKY130 incluye
A/B con datos comunes, IO, PR y HD. No se presentan como PDK completos
para todas las macroceldas: SRAM y bibliotecas adicionales no están
incluidas. El contenido de las familias data no tiene ABI de CPU.
`dotfiles eda pdk gf180` y `dotfiles eda pdk sky130` devuelven rutas
administradas; no exportan PDK_ROOT ni PDK. Las variantes se seleccionan
por proyecto y nunca se mezclan.

Evidencia: ocho SHA-256 oficiales y tamaños verificados, extracción
y activación real de ambos payloads, segundo ciclo sin descarga.
Pruebas negativas de lista modificada y solapamiento de archivos.
El contador mapeado con Yosys/ABC a Liberty TT de gf180mcuC 9t5v0
y sky130A HD pasa GLS funcional con modelos Verilog de su propia
biblioteca (sin SDF). No se confunde mapeo funcional con signoff.

## V5 — fuente ORFS y gate OpenROAD

ORFS es ahora un módulo Core gestionado por C4. Se fija el commit
8ba54e723175036fbe1a3541c7a1141cfc4f83b9, árbol
66e66aa43361689b1709926e837cf2b8d2623e71 y el tar determinista
`git -c tar.umask=0022 archive --format=tar --prefix=orfs/ COMMIT`
de 1,114,152,960 bytes con SHA-256
e483b67a27487a92411208290eb361e1604f47d6b67dd1053a109af6a552e7c8.
Este último digest se calculó sobre el árbol Git verificado, no es un
digest de release upstream. Fetch exacto y verificación de commit/tree,
sin checkout de submódulos, luego el mismo extractor y recibo C4.
Descarga y activación reales, segundo ciclo sin fetch. La ruta se consulta
con `dotfiles eda orfs-path`; no se ejecuta setup.sh, no se instala un
segundo Yosys y no se toca /opt. Las fuentes y lock Python están
disponibles pero el runtime ORFS completo no está preparado.

OpenROAD/OpenSTA son obligatorios y tienen gate explícito pending en
setup/vlsi-gates.conf. No se ejecutó otra compilación Bazel tras el
bloqueo de seguridad de V0.1. Se revisaron alternativas anteriores:
Precision Innovations 2024-12-14 no tiene Noble ni hashes oficiales de
assets, y VaultLink ofrece Noble sin digest vinculado a la revisión
de ORFS. Ninguna alternativa se aprobó. Plan, install/update y doctor
informan el gate; install/update no escriben estado ni enlaces ni
declaran Core aplicado mientras persista. Las regresiones de otros
proveedores simulan el gate aprobado únicamente en sus fixtures;
un caso separado usa la decisión real y comprueba ausencia de cambios.

Comparación real (tests/pdk-correspondence.py):
- GF180 C coincide en espesores de routing (Metal5 0.99 µm), D
  difiere (1.19 µm); ORFS y Ciel tienen 229 macros y 229 celdas para
  cada una de TT/FF/SS, pero tres Liberty tienen bytes distintos.
  Hay diferencias de pines en 227 macros (por ejemplo addf_1 tiene
  VNW/VPW en Ciel además de VDD/VSS, no en el LEF ORFS).
- SKY130A tiene espesores de routing iguales, Liberty TT con 428
  nombres de celdas iguales pero bytes distintos; la unión LEF HD/EF
  tiene 445 macros frente a 441 ORFS (diferencia simétrica 6 y pines
  distintos en dos macros).
- La comparación estricta falla de manera deliberada ante las
  diferencias. C es candidata GF180; SKY130A HD es candidata SKY130.
  No se sustituye una plataforma vendorizada por los assets Ciel.
  KLayout Python 0.30.13 (wheel verificado contra lock ORFS y PyPI)
  confirmó GDS: GF180 C 229 celdas comunes, 227 con polígonos
  diferentes y capas Ciel adicionales (21,10) y (204,10); SKY130A
  437 comunes, 10 con polígonos diferentes, capas iguales.
  Las cajas de las celdas comunes coinciden, lo que no garantiza
  geometría ni equivalencia de tecnología. Falta cotejar decks/RC,
  STA, DRC y LVS del flujo físico.

## V6 — verificadores y evidencia física acotada

Core declara physical-verification (APT magic, klayout y netgen-lvs;
no netgen de mallas), klayout-python y vlsi-signoff. El ejecutable
netgen-lvs está documentado en el paquete Debian Trixie. Arch no
tiene proveedor aprobado Magic/Netgen LVS y no se usa AUR. En el
rootfs Noble verificado APT indicó Magic 8.3.105+ds.1-1.1,
Netgen LVS 1.5.133-1.2 y KLayout 0.28.16-0ubuntu0.24.04.1.
La descarga APT de sus dependencias (142 MB previstos) se detuvo
por política de red hacia archive.ubuntu.com:80; no se eludió el
bloqueo. No se certifica ejecución de Magic, Netgen ni KLayout GUI
con estos PDK, ni se instala en el anfitrión.

El wheel KLayout Python 0.30.13 x86_64 CPython 3.12 se fija con
hash oficial PyPI y el mismo hash del lock ORFS. Se extrae C4
sin pip, se comprueba ABI antes de descargar y se importa desde
el payload exacto. Otras ABI Python están pendientes; no se
sustituye el intérprete del sistema. Activación real y repetición
sin descarga. `dotfiles eda klayout-python script.py [args]`
ejecuta con sys.path acotado y sin escribir bytecode. Los nativos
se invocan por ruta /usr/bin, sin loader de OSS; `dotfiles eda
pdk-tool gf180mcuC magic ...` (también KLayout y netgen-lvs, y
variantes Ciel explícitas) fija PDK y PDK_ROOT sólo para el hijo.

**Decks reales SKY130 de ORFS, KLayout Python 0.30.13:**
tests/physical-smoke.sh genera geometría de metal1: rectángulo de
0.5 µm de ancho, 0 violaciones; 0.1 µm, 1 violación m1.1. LVS toma
el inversor sky130_fd_sc_hd__inv_1 del GDS y CDL vendorizados de
la misma revisión; coincide el netlist y deja de coincidir al
retirar un transistor del CDL de prueba. Se inspeccionan items
del reporte y resultado textual, no sólo exit code (el runner
LVS reporta también mismatch con rc=0). No se usó CDL de Ciel
con GDS ORFS. Las pruebas son de regla y celda, no un contador
enrutado; GF180 DRC/LVS nativos, signoff completo y compatibilidad
ORFS/Ciel siguen bloqueados en setup/vlsi-gates.conf.

## V7 — interfaz de proyecto ASIC

`templates/ASIC/` contiene la estructura acordada, Makefile, selección de
tecnología, lista RTL, SDC de referencia, ejemplo FPV y driver Python.
No crea proyectos ni sustituye archivos personales desde el bootstrap.
Copiar sólo a una carpeta ASIC que todavía no exista, junto a RTL/SIM/C0DE/ISE.
Los objetivos lógicos se ejecutan de forma independiente mediante dotfiles
eda; cada ejecución tiene un directorio nuevo bajo build. Las variantes
aprobadas para la prueba son GF180 C 9t5v0 TT y SKY130A HD TT. No se usan
rutas globales de EDA ni se escriben los payloads verificados.

Prueba funcional tests/asic-smoke.sh, con los artefactos anteriores ya
preparados y un proyecto temporal con espacios: lint Verilator, RTL,
FPV SBY/Z3, síntesis genérica y mapeada, LEC EQY genérica y GLS GF180
pasaron; síntesis y GLS SKY130 también pasaron. SBY no acepta la ruta
absoluta de trabajo con espacios en sus comandos internos; se corrigió
usando el destino relativo a ASIC. La prueba floorplan falla como se
espera sin añadir salidas. El contador modificado para incrementar en dos
falla por su aserción y conserva el hash del VCD anterior. LEC no demuestra equivalencia de la netlist
mapeada y GLS no anota retardos SDF. Los ocho objetivos físicos son gates
explícitos y no se anuncian como implementados. Tests/asic.py comprueba
gates, parámetros no admitidos, rutas relativas, enlace de build ajeno,
despacho y preservación de ejecuciones anteriores con fixtures sin red.

Dado que OpenROAD/OpenSTA y signoff siguen pendientes, V1–V7 no constituyen
un Core certificado ni un flujo RTL-to-GDSII completo. Antes de migrar
v1.0.0 en Workstation, conservar la versión instalada y ejecutar plan;
no intentar forzar la instalación ni marcar los gates como listos.

## V7.1 — interfaz y equivalencia mapeada

Se mantiene el gate físico. Make incorpora check (control lógico completo
con una sola síntesis compartida entre ambas LEC y GLS), gui (RUN y VIEW
explícitos, GTKWave/KLayout nativos) y clean (archivo no destructivo de
una sola ejecución con recibo); place/route/gds son alias de
placement/routing/gdsii. all se detiene antes de generar resultados si
el flujo físico no está aprobado. No adopta directorios de build antiguos
sin recibo. GUI se probó por despacho simulado, no apertura de ventana.

Evidencia real Debian 13 x86_64: se volvieron a activar OSS-1 y los dos
payloads Ciel mediante SHA-256 y C4 en HOME temporal. tests/asic-smoke.sh
ejecutó check completo de contador en ambos PDK, con espacio en la ruta
del proyecto. EQY demostró RTL vs genérica y RTL vs mapeada usando modelos
funcionales de la misma Liberty, con hierarchy -simcheck y check -assert;
la celda sin modelo se rechaza, no es blackbox. Por cada tecnología
se cambió una entrada D de la netlist a 0 y EQY dio FAIL rc=2; una celda
sin modelo produjo error de jerarquía. El hash de la netlist positiva
se conservó. GLS funcional pasó sobre la misma netlist mapeada; no SDF.
La prueba alterada de RTL falló por aserción y clean archivó el VCD
positivo conservando su SHA-256. No se certifica una netlist posruteo.

## V5–V6.1 — ruta de cierre físico

Se volvió a consultar la documentación **de las revisiones fijadas**:
OpenROAD sigue requiriendo Bazel 9.3.2, el gitlink OpenSTA es
openroad/sta 39f9dec68a07d658b38d7d99a493479e077c1c30. No se repitió
el build bloqueado en V0.1 ni la descarga APT bloqueada en V6.
No hay OpenROAD/STA, Magic/KLayout GUI/Netgen nativos ni VM Noble
disponibles en el entorno Debian13 actual. La suite OSS-1 instalada
no incluye OpenROAD. Se conserva la combinación exacta y los gates.

Hallazgo adicional: ORFS gf180/config.mk no declara decks DRC/LVS
ni CDL_FILE públicos, y el Makefile puede generar textos "not
supported on this platform" con rc=0. Es distinto de un reporte
sin violaciones. GF180 Ciel C contiene sus propios decks Ruby
(KLayout DRC/LVS), Magic y Netgen, pero no corresponde geométricamente
a las vistas vendorizadas de ORFS. SKY130hd declara sus propios GDS,
Liberty, LEF, CDL y decks Python; no usar Ciel como sustituto.
Se separan ambas rutas tecnológicas. No se aprueba una nueva
plataforma GF180 sin cotejar todas las vistas, RC y decks.

Se agregan candidatos de configuración y SDC del contador para
ORFS bajo tests/vlsi/orfs (no ejecutados) y comprobación estricta
de reportes SKY130 en tests/physical-reports.py: no acepta
placeholder GF180, DRC con violaciones o reporte inválido, LVS
mismatch aun con rc=0, ni resultados sin SPEF. Cuatro pruebas
simuladas del contrato; no son signoff. La receta detallada
[NOBLE_VLSI_VALIDATION.md](NOBLE_VLSI_VALIDATION.md) fija requisitos
de VM, dependencias, revisiones, build, runtime hash-pinned, pruebas
físicas y verificación de evidencias. No ejecuta instalaciones
administrativas en el anfitrión ni habilita un bypass del preflight.

## V5–V7.2 — cambio de arquitectura: flujo directo

Open PDKs pasa a ser la única referencia tecnológica de la arquitectura
objetivo. GF180MCU C primero, SKY130A HD después. ORFS se conserva
temporalmente en el manifiesto hasta validar el reemplazo; no se
cambian los objetivos productivos de ASIC ni se levantan los gates.
El laboratorio independiente tests/vlsi/direct consume los config.tcl
de tecnología/SCL, tracks, RCX, maestros, mapas y decks de los assets
C4 ya fijados; reutiliza stream_out.py de LibreLane por hash, sin
instalar ni ejecutar ese framework.

La auditoría real de ambos PDK confirmó la cobertura de todos los
nombres Liberty en LEF/GDS/CDL/Verilog; GF180 endcap presenta VNW/VPW
sólo en CDL, pendiente de extracción y LVS. No se mezclan datos ORFS.
VaultLink publica mD5 (no SHA-256) para su DEB Noble. LibreLane
3.0.17 es el candidato precompilado independiente: SHA-256 de asset
publicado, manifiesto de herramientas efectivamente verificado.
El entorno impidió el aislamiento de ejecución, no se descargó el
AppImage ni se relajaron controles. Los candidatos Tcl físicos y
controles de reportes se prueban sólo en alcance documental/simulado,
no con un binario OpenROAD real. Guía y evidencias en
[DIRECT_VLSI_VALIDATION.md](DIRECT_VLSI_VALIDATION.md).

## Línea A — laboratorio y cierre de Core

El laboratorio tests/vlsi/lab.sh permite prepare/verify/eda/smoke y
counter por tecnología sin ejecutar el bootstrap. Se prepararon OSS-1
y los dos PDK en HOME/XDG privados, repetición sin descarga. Se detectó
y corrigió la escritura de bytecode Python en OSS-1 durante SBY;
C3 restauró el activador, se conservó el payload alterado y una
nueva copia verificada pasó los tres smoke reales con huella intacta.
Los contadores GF180 C y SKY130A HD pasaron check (LEC genérica y
mapeada, GLS), conservaron RUN/input y su SHA-256; el preflight de
celdas del laboratorio reconoció 9 y 8 tipos respectivamente y no
detectó exclusiones de síntesis. El runner bloquea entradas alteradas.

KLayout Python 0.30.13 se instaló y ejecutó con un intérprete CPython
3.12.14 disponible aparte del sistema Debian 13. Leyó los GDS exactos,
rechazó un GDS corrupto; endcap GF180 muestra sólo VDD/VSS como
etiquetas eléctricas directas, sin resolver VNW/VPW del CDL. SKY130
inv_1 muestra las seis etiquetas esperadas. Huella del wheel intacta.
El lab con Python 3.13 del sistema rechazó la ABI antes de instalar.
No se certifican DRC/LVS ni verificadores nativos.

Los bloqueos del proveedor OpenROAD/OpenSTA y de signoff siguen
intactos. La receta mínima de validación externa y migración está en
[CORE_COMPLETION.md](CORE_COMPLETION.md); ORFS y la plantilla productiva
se mantienen hasta completar pruebas físicas.

## Línea A — Core Installation Release

Decisión posterior a la auditoría anterior: Core se instala sin esperar la
validación física integral. `openroad` y `vlsi-signoff` son capacidades
diferidas (no opcionales); `orfs` es experimental, no se selecciona
automáticamente. Se conservan el catálogo, scripts y copias experimentales,
y los dos registros pending de setup/vlsi-gates.conf. OSS CAD Suite,
GF180MCU, SKY130, KLayout Python, Magic, KLayout y Netgen siguen en Core.
Open PDKs es la única fuente tecnológica del flujo directo; ORFS no es
dependencia del flujo objetivo. Los objetivos físicos productivos siguen
rechazándose, incluso con un OpenROAD externo disponible. La existencia de
herramientas no equivale a signoff. Ver
[Core Installation Release](CORE_INSTALLATION_RELEASE.md) para instalación
y migración; [CORE_COMPLETION.md](CORE_COMPLETION.md) para evidencia y
validación física externa.
