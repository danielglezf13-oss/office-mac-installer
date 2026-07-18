#!/bin/zsh
# ==============================================================================
# 🚀 INSTALADOR INDEPENDIENTE - MICROSOFT OFFICE (MAC)
# ==============================================================================
# Consola interactiva standalone (no depende de los otros scripts del
# "toolkit" de onboarding) para instalar solo la suite de Microsoft Office
# en una Mac. Descarga los instaladores oficiales (.pkg) desde un release
# privado de GitHub y lanza el asistente gráfico de cada uno.
#
# Pensado para casos donde solo se necesita reinstalar/actualizar Office
# sin correr todo el flujo de onboarding completo.
#
# Los valores marcados como <REEMPLAZAR> deben configurarse antes de usarlo
# en un caso real.
# ==============================================================================

# ------------------------------------------------------------------------------
# ☁️ CONFIGURACIÓN DEL REPOSITORIO GITHUB (token vía variable de entorno)
# ------------------------------------------------------------------------------
# <REEMPLAZAR>: repositorio privado donde están subidos los instaladores de
# Office como "release assets".
readonly MI_REPO="<TU_USUARIO_GITHUB>/<TU_REPOSITORIO_PRIVADO>"
# <REEMPLAZAR>: tag del release de GitHub que contiene esa versión de Office.
readonly MI_RELEASE="v1.0.0"

if [[ -n "${MI_GH_TOKEN:-}" ]]; then
    MI_TOKEN="$MI_GH_TOKEN"
else
    echo "=================================================="
    echo "🔐 No se detectó un token en el entorno."
    echo "=================================================="
    read -rs "MI_TOKEN?Introduce tu Token de Acceso de GitHub (no se mostrará): "
    echo ""
fi
readonly MI_TOKEN

if [[ -z "$MI_TOKEN" ]]; then
    echo "❌ ERROR: No se proporcionó ningún Token de Acceso de GitHub."
    exit 1
fi
# ------------------------------------------------------------------------------

readonly DIR_SCRIPT="${0:A:h}"
readonly CARPETA_DESCARGAS="$HOME/Downloads/office_install"
readonly RUTA_TEMPORAL="/tmp/office_deploy_tmp"

mkdir -p "$RUTA_TEMPORAL"
mkdir -p "$CARPETA_DESCARGAS"

# ==============================================================================
# 🧼 MECANISMO DE LIMPIEZA AUTOMÁTICA
# ==============================================================================
# Se ejecuta al salir normalmente (opción "X") o si el usuario interrumpe el
# script. Cierra la sesión de "gh" y borra los instaladores descargados y
# carpetas temporales para no dejar residuos ni credenciales en disco.
funcion_limpieza_critica() {
    local estado_salida="${1:-1}"
    trap - INT TERM
    echo -e "\n\n🧹 [LIMPIEZA DE SEGURIDAD] Eliminando archivos residuales..."

    gh auth logout --hostname github.com < /dev/null &> /dev/null
    [[ -d "$CARPETA_DESCARGAS" ]] && rm -rf "$CARPETA_DESCARGAS"
    [[ -d "$RUTA_TEMPORAL" ]] && rm -rf "$RUTA_TEMPORAL"

    echo "✅ Entorno limpio. Proceso finalizado."
    exit "$estado_salida"
}
trap "funcion_limpieza_critica 1" INT TERM

clear

# ==============================================================================
# ☁️ CONEXIÓN A GITHUB CLI
# ==============================================================================
echo "=================================================="
echo " ☁️ CONECTANDO CON REPOSITORIO DE ASSETS (GITHUB) "
echo "=================================================="

if ! command -v gh &> /dev/null; then
    echo "⚙️ Instalando herramienta de GitHub (gh)..."
    HOMEBREW_NO_AUTO_UPDATE=1 brew install gh
fi

echo "🔐 Autenticando temporalmente con token..."
unset GH_TOKEN GITHUB_TOKEN 2>/dev/null
echo "$MI_TOKEN" | gh auth login --with-token || {
    echo "❌ ERROR: El Token es inválido o expiró."
    exit 1
}
echo "✅ Autenticación exitosa."
sleep 1

# ==============================================================================
# 📋 CATÁLOGO DE COMPONENTES DE OFFICE
# ==============================================================================
readonly APPS_MAESTRAS=("Microsoft Excel" "Microsoft PowerPoint" "Microsoft Word")

# Nombre exacto de cada asset tal como está subido al release de GitHub.
# <REEMPLAZAR> con los nombres reales de tus instaladores (deben coincidir
# carácter por carácter con el nombre del archivo en el release).
typeset -A ARCHIVOS_LOCALES=(
    "Microsoft Excel"      "Microsoft_Excel_Installer.pkg"
    "Microsoft PowerPoint" "Microsoft_PowerPoint_Installer.pkg"
    "Microsoft Word"       "Microsoft_Word_Installer.pkg"
)

# Ruta donde se instala cada app en /Applications, usada para detectar si ya
# está instalada al escanear el sistema.
typeset -A RUTAS_APPS=(
    "Microsoft Excel"      "/Applications/Microsoft Excel.app"
    "Microsoft PowerPoint" "/Applications/Microsoft PowerPoint.app"
    "Microsoft Word"       "/Applications/Microsoft Word.app"
)

# ==============================================================================
# 🛠️ FUNCIONES DE INSTALACIÓN Y ESCANEO
# ==============================================================================
notificacion_mac() { osascript -e "display notification \"$2\" with title \"$1\" sound name \"Glass\""; }
leer_teclado_seguro() { local entrada=""; vared -p "$1" entrada; echo "$entrada"; }

# Descarga un asset (archivo) desde un release de GitHub usando la GitHub
# CLI para resolver la URL del asset y curl (con el token) para bajarlo.
descargar_asset_git() {
    local file="$1" destino_dir="$2"
    local destino_ruta="$destino_dir/$file"

    echo -e "\n🔎 -> [GIT] Localizando \"$file\" en el release $MI_RELEASE..."
    local raw_response

    # Capturamos la respuesta cruda de la API de GitHub
    raw_response=$(gh api "repos/$MI_REPO/releases/tags/$MI_RELEASE" --jq ".assets[] | select(.name==\"$file\") | .url" 2>/dev/null)

    # Limpieza de comillas, saltos de línea y espacios que a veces vienen
    # en la respuesta cruda de la API.
    local asset_url
    asset_url=$(echo "$raw_response" | tr -d '"' | tr -d '[:space:]')

    # Se valida que la URL no esté vacía, no sea "null" y tenga forma de URL
    # válida antes de intentar descargar, para dar un mensaje de error claro
    # en vez de que curl falle con un mensaje confuso.
    if [[ -z "$asset_url" || "$asset_url" == "null" || "$asset_url" != http* ]]; then
        echo -e "\n❌ ERROR: No se pudo obtener una URL de descarga válida."
        echo -e "📌 RESPUESTA DE GITHUB: ${raw_response:-[Vacío / Error de conexión]}"
        echo -e "⚠️  Esto suele pasar si el Token de GitHub expiró o no tiene acceso al repositorio."
        return 1
    fi

    echo "⬇️  -> [GIT] Descargando $file..."
    curl -L \
        -H "Authorization: token $MI_TOKEN" \
        -H "Accept: application/octet-stream" \
        -o "$destino_ruta" \
        --progress-bar \
        "$asset_url"
}

typeset -A MARCAS
readonly total_apps=${#APPS_MAESTRAS[@]}

# Revisa qué componentes de Office ya están instalados en /Applications y
# actualiza el estado que se muestra en el menú.
escanear_aplicaciones() {
    for i in {1..$total_apps}; do
        local app="${APPS_MAESTRAS[$i]}"
        local ruta_verificar="${RUTAS_APPS[$app]}"
        if [[ -d "$ruta_verificar" ]]; then
            MARCAS[$i]="[YA INSTALADA]"
        else
            if [[ "${MARCAS[$i]}" != "[X]" ]]; then
                MARCAS[$i]="[ ]"
            fi
        fi
    done
}

# Descarga (si hace falta) el instalador .pkg de una app y lanza el
# asistente gráfico nativo de macOS, esperando confirmación manual del
# usuario al terminar (los instaladores de Office no se pueden automatizar
# de forma silenciosa sin privilegios especiales).
ejecutar_instalacion_local() {
    local name="$1" file="$2"
    local ruta_final="$CARPETA_DESCARGAS/$file"

    echo -e "\n📦 -> [PREPARANDO] Descargando instalador nativo de $name..."
    if [[ ! -f "$ruta_final" ]]; then
        descargar_asset_git "$file" "$CARPETA_DESCARGAS"
    fi

    if [[ ! -f "$ruta_final" || ! -s "$ruta_final" ]]; then
        echo -e "\n❌ ERROR: Falló la descarga de: $file"
        read -r; return 1
    fi

    notificacion_mac "Instalación en Curso" "Instalando $name."

    # Lanzar instalador gráfico oficial de macOS
    open "$ruta_final"

    echo -e "\n🖐️  Completa la instalación del paquete en la ventana asistente."
    echo "🟢 Cuando finalices el asistente, regresa aquí y presiona [ENTER]."
    read -r
}

# ==============================================================================
# 🔄 FLUJO INTERACTIVO
# ==============================================================================
escanear_aplicaciones

while true; do
    clear
    echo "=================================================="
    echo "   Consola de Instalación Microsoft Office Mac   "
    echo "=================================================="
    echo "🛠️  COMPONENTES DISPONIBLES EN RELEASE $MI_RELEASE:"
    echo "--------------------------------------------------"

    typeset -A MAPEO_VISUAL
    local contador_visual=1

    for i in {1..$total_apps}; do
        if [[ "${MARCAS[$i]}" != "[YA INSTALADA]" ]]; then
            printf "  %2d) %-5s %s\n" "$contador_visual" "${MARCAS[$i]}" "${APPS_MAESTRAS[$i]}"
            MAPEO_VISUAL[$contador_visual]=$i
            ((contador_visual++))
        fi
    done

    if [[ $contador_visual -eq 1 ]]; then
        echo "  🥳 ¡Felicidades! Toda la suite de Office ya está en /Applications."
    fi

    echo "--------------------------------------------------"
    echo "✅ APLICACIONES YA DETECTADAS EN EL SISTEMA:"
    echo "--------------------------------------------------"
    for i in {1..$total_apps}; do
        if [[ "${MARCAS[$i]}" == "[YA INSTALADA]" ]]; then
            echo "  • ${APPS_MAESTRAS[$i]}"
        fi
    done

    echo "--------------------------------------------------"
    echo "   0) 🚀 EJECUTAR TANDA DE INSTALACIONES"
    echo "   R) 🔄 RE-ESCANEAR APLICACIONES"
    echo "   X) 🚪 SALIR Y LIMPIAR"
    echo "--------------------------------------------------"

    SELECCION=$(leer_teclado_seguro "👉 Elige una opción o marca un número: ")
    SELECCION="${SELECCION##[[:space:]]##}"
    SELECCION="${SELECCION%%[[:space:]]##}"
    local SELECCION_UP="${SELECCION:u}"

    if [[ "$SELECCION_UP" == "X" ]]; then
        funcion_limpieza_critica 0
    elif [[ "$SELECCION_UP" == "R" ]]; then
        escanear_aplicaciones
        continue
    elif [[ "$SELECCION" == "0" || -z "$SELECCION" ]]; then
        echo -e "\n🚀 Iniciando descargas e instalaciones seleccionadas..."
        for i in {1..$total_apps}; do
            if [[ "${MARCAS[$i]}" == "[X]" ]]; then
                local app="${APPS_MAESTRAS[$i]}"
                ejecutar_instalacion_local "$app" "${ARCHIVOS_LOCALES[$app]}"
                MARCAS[$i]="[YA INSTALADA]"
            fi
        done
        escanear_aplicaciones
        echo -e "\n✅ Proceso completado. Presiona [ENTER] para ir al menú..."
        read -r
        continue
    fi

    if [[ "$SELECCION" -gt 0 && "$SELECCION" -lt $contador_visual ]]; then
        local indice_real=${MAPEO_VISUAL[$SELECCION]}
        if [[ "${MARCAS[$indice_real]}" == "[ ]" ]]; then
            MARCAS[$indice_real]="[X]"
        elif [[ "${MARCAS[$indice_real]}" == "[X]" ]]; then
            MARCAS[$indice_real]="[ ]"
        fi
    fi
done
