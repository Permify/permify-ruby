#!/bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="${SCRIPT_DIR}/.."
DEFAULT_OPENAPI_FILE="${SCRIPT_DIR}/openapi.json"
DEFAULT_GEM_NAME="permify"
DEFAULT_MODULE_NAME="Permify"

usage() {
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Generate Ruby SDK from OpenAPI specification and update project directory"
    echo ""
    echo "Options:"
    echo "  -i, --input FILE        OpenAPI JSON file (default: ${DEFAULT_OPENAPI_FILE})"
    echo "  -g, --gem NAME          Ruby gem name (default: ${DEFAULT_GEM_NAME})"
    echo "  -m, --module NAME       Module name (default: ${DEFAULT_MODULE_NAME})"
    echo "  -h, --help              Show this help message"
    echo ""
    echo "This script will update the following:"
    echo "  - ../lib (generated Ruby SDK library)"
    echo ""
    echo "Examples:"
    echo "  $0                                    # Use defaults"
    echo "  $0 -i swagger.json                    # Custom input file"
    echo "  $0 -g custom-gem -m CustomModule      # Custom gem and module name"
}

OPENAPI_FILE="${DEFAULT_OPENAPI_FILE}"
GEM_NAME="${DEFAULT_GEM_NAME}"
MODULE_NAME="${DEFAULT_MODULE_NAME}"

while [[ $# -gt 0 ]]; do
    case $1 in
        -i|--input)
            OPENAPI_FILE="$2"
            shift 2
            ;;
        -g|--gem)
            GEM_NAME="$2"
            shift 2
            ;;
        -m|--module)
            MODULE_NAME="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

if [[ ! -f "${OPENAPI_FILE}" ]]; then
    echo "Error: OpenAPI file '${OPENAPI_FILE}' not found"
    exit 1
fi

# Check if Java is available
if ! command -v java &> /dev/null; then
    echo "Error: Java is required but not installed"
    exit 1
fi

TEMP_OUTPUT_DIR=$(mktemp -d)
trap 'rm -rf "${TEMP_OUTPUT_DIR}"' EXIT

OPENAPI_ABSOLUTE_PATH=$(realpath "${OPENAPI_FILE}")

OPENAPI_VERSION=$(grep -o '"version": *"[^"]*"' "${OPENAPI_FILE}" | cut -d '"' -f 4)
if [[ -z "${OPENAPI_VERSION}" ]]; then
    echo "Error: Could not extract version from OpenAPI file"
    exit 1
fi
OPENAPI_VERSION="${OPENAPI_VERSION#v}"

echo "Generating Ruby SDK..."
echo "  OpenAPI file: ${OPENAPI_ABSOLUTE_PATH}"
echo "  OpenAPI version: ${OPENAPI_VERSION}"
echo "  Gem name: ${GEM_NAME}"
echo "  Module name: ${MODULE_NAME}"
echo "  Temp directory: ${TEMP_OUTPUT_DIR}"
echo ""

# Download OpenAPI Generator CLI JAR if not present
GENERATOR_JAR="${SCRIPT_DIR}/openapi-generator-cli.jar"
if [[ ! -f "${GENERATOR_JAR}" ]]; then
    echo "Downloading OpenAPI Generator CLI..."
    curl -L -o "${GENERATOR_JAR}" https://repo1.maven.org/maven2/org/openapitools/openapi-generator-cli/7.2.0/openapi-generator-cli-7.2.0.jar
fi

# Generate SDK using OpenAPI Generator CLI
java -jar "${GENERATOR_JAR}" generate \
    -i "${OPENAPI_ABSOLUTE_PATH}" \
    -g ruby \
    -o "${TEMP_OUTPUT_DIR}" \
    --additional-properties=gemName="${GEM_NAME}" \
    --additional-properties=moduleName="${MODULE_NAME}" \
    --additional-properties=gemVersion="${OPENAPI_VERSION}" \
    --additional-properties=gemLicense="AGPL-3.0" \
    --additional-properties=gemAuthor="Ufuk Civan Atbas" \
    --additional-properties=gemAuthorEmail="ufuk.civan@fusionauth.io" \
    --additional-properties=gemHomepage="https://permify.co" \
    --additional-properties=gemSummary="Permify is an open source authorization service for creating fine-grained and scalable authorization systems." \
    --additional-properties=gemDescription="Permify is an open source authorization service for creating fine-grained and scalable authorization systems." \
    --skip-validate-spec


if [[ $? -ne 0 ]]; then
    echo ""
    echo "❌ Failed to generate Ruby SDK"
    exit 1
fi

echo "Updating SDK project directory..."

# Copy lib directory
LIB_DIR="${PROJECT_ROOT}/lib"
if [[ -d "${TEMP_OUTPUT_DIR}/lib" ]]; then
    echo "  Updating ${LIB_DIR}"
    rm -rf "${LIB_DIR}"
    cp -r "${TEMP_OUTPUT_DIR}/lib" "${LIB_DIR}"
else
    echo "Error: Could not find generated lib directory"
    exit 1
fi

# Copy gemspec file
if [[ -f "${TEMP_OUTPUT_DIR}/${GEM_NAME}.gemspec" ]]; then
    echo "  Updating ${GEM_NAME}.gemspec"
    cp "${TEMP_OUTPUT_DIR}/${GEM_NAME}.gemspec" "${PROJECT_ROOT}/"
fi

# Copy other important files
for file in Gemfile Rakefile README.md .gitignore .rspec; do
    if [[ -f "${TEMP_OUTPUT_DIR}/${file}" ]]; then
        echo "  Updating ${file}"
        cp "${TEMP_OUTPUT_DIR}/${file}" "${PROJECT_ROOT}/"
    fi
done

# Copy spec directory if it exists
if [[ -d "${TEMP_OUTPUT_DIR}/spec" ]]; then
    echo "  Updating spec directory"
    rm -rf "${PROJECT_ROOT}/spec"
    cp -r "${TEMP_OUTPUT_DIR}/spec" "${PROJECT_ROOT}/"
fi

echo ""
echo "✅ Ruby SDK generated and updated at: ${PROJECT_ROOT}"