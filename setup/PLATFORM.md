# Plataforma de Core

Ubuntu 24.04 LTS (Noble) es la única plataforma soportada. El preflight
valida `ID=ubuntu` y `VERSION_ID=24.04` de `os-release` antes de crear
estado, enlazar archivos, sincronizar Git o invocar APT. La detección lee
datos de `/etc/os-release` o, si falta, de `/usr/lib/os-release`.
`ID_LIKE` se muestra como información y no determina soporte.

`install`, `update` y `plan` verifican las arquitecturas y ABI declaradas
para cada artefacto. Conservar una fila ARM64 en el catálogo no certifica
una instalación completa para esa arquitectura. `link` no necesita APT
pero exige Ubuntu 24.04. `doctor` informa cuando la plataforma está fuera
del alcance. La recuperación C3 y la migración de integridad permiten
consultas en seco fuera de Noble.

El código anterior de `dotfiles update` exige en el candidato archivos
que pertenecían al backend retirado. Para el primer salto desde esa
revisión usa un avance Git explícito en un árbol limpio y, a continuación,
`dotfiles install`. Ejecuta estos comandos en Ubuntu 24.04.

```bash
git status --short --branch
git fetch origin
git merge --ff-only origin/dev
dotfiles install
```

`tests/platform.py` comprueba la detección de Noble, las ABI, el plan
de solo lectura y el rechazo temprano de otras distribuciones, derivadas
y versiones de Ubuntu con fixtures que registran cualquier escritura.
[Gestión de paquetes](PACKAGES.md)
