# Instalador standalone de Microsoft Office (Mac)

Consola interactiva en Zsh para instalar únicamente la suite de Microsoft
Office (Excel, PowerPoint, Word) en una Mac. Descarga los instaladores
oficiales `.pkg` desde un release privado de GitHub y guía al usuario a
través del asistente gráfico de cada uno.

Es un script independiente: no depende de otros scripts de onboarding, para
poder usarse solo cuando alguien necesita reinstalar o actualizar Office sin
correr todo el flujo completo de preparación de una Mac nueva.

> ⚠️ **Nota de portafolio:** esta es una versión sanitizada de un proyecto
> real. Se reemplazaron el usuario/repositorio de GitHub y los nombres
> exactos de los instaladores por valores de ejemplo marcados como
> `<REEMPLAZAR>`. No contiene tokens, credenciales ni URLs privadas.

## Qué hace

1. Pide (o reutiliza) un token de acceso de GitHub de forma segura, sin
   pasarlo nunca como argumento de línea de comandos.
2. Se autentica en la GitHub CLI (`gh`) con ese token.
3. Escanea `/Applications` para detectar qué componentes de Office ya están
   instalados.
4. Muestra un menú donde el usuario marca qué componentes instalar
   (Excel, PowerPoint, Word, o los tres).
5. Para cada componente seleccionado:
   - Descarga el `.pkg` correspondiente desde el release privado de GitHub
     (vía `gh api` para resolver la URL del asset + `curl` con el token
     para bajarlo).
   - Abre el instalador gráfico nativo de macOS y espera confirmación
     manual del usuario al terminar (los instaladores de Office requieren
     pasos interactivos y no se pueden automatizar de forma silenciosa sin
     privilegios especiales).
6. Al salir (opción `X`) o si el usuario interrumpe el proceso, ejecuta una
   limpieza automática: cierra la sesión de `gh` y borra los instaladores
   descargados y carpetas temporales, para no dejar residuos ni
   credenciales en disco.

## Qué se sanitizó respecto al original

- Usuario de GitHub y nombre del repositorio → placeholders
  `<TU_USUARIO_GITHUB>` / `<TU_REPOSITORIO_PRIVADO>`.
- Tag del release real → `v1.0.0` de ejemplo.
- Nombres exactos de los archivos `.pkg` (que incluían números de versión
  específicos del entorno original) → nombres genéricos
  (`Microsoft_Excel_Installer.pkg`, etc.).
- Ningún token, contraseña ni URL privada aparece en texto plano; el script
  ya estaba diseñado para pedir el token de forma interactiva o reutilizarlo
  desde una variable de entorno, y nunca imprimirlo.

## Aspectos técnicos destacables

- **Manejo seguro de secretos**: el token de GitHub solo vive en memoria del
  proceso (variable de entorno / `read -s`), nunca como argumento visible en
  `ps aux` ni en el historial de la shell.
- **Validación defensiva de la respuesta de la API**: antes de intentar
  descargar, se limpia y valida que la URL del asset no esté vacía, no sea
  `"null"` y tenga forma de URL válida — así se distingue claramente un
  token inválido/expirado de un problema de red, en vez de que `curl`
  falle con un error confuso.
- **Limpieza defensiva** con `trap`, tanto al salir normalmente como si el
  proceso se interrumpe a la mitad (Ctrl+C).
- **Reutilización de token entre scripts**: si se llama desde otro script
  del mismo flujo (por ejemplo, el toolkit de onboarding completo) y ya
  existe la variable de entorno `MI_GH_TOKEN`, no vuelve a pedir el token.

## Requisitos

- macOS con `zsh` (usa sintaxis específica de zsh como `typeset -A` y
  `${0:A:h}`).
- [Homebrew](https://brew.sh) instalado.
- [GitHub CLI (`gh`)](https://cli.github.com) (se instala automáticamente
  vía Homebrew si no está presente).
- Un token de acceso personal de GitHub con permisos sobre el repositorio
  privado configurado.
