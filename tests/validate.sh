#!/bin/bash
# Engine REST API Specification Validator
# Validates YAML syntax and OpenAPI structure

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "=============================================="
echo "Engine REST API - Specification Validator"
echo "=============================================="
echo ""

ERRORS=0
WARNINGS=0

# Function to check if a command exists
command_exists() {
    command -v "$1" &> /dev/null
}

# Step 1: Check YAML syntax for all files
echo "Step 1: Checking YAML syntax..."
echo "----------------------------------------------"

YAML_FILES=$(find "$ROOT_DIR" -name "*.yaml" -type f)
YAML_COUNT=0
YAML_ERRORS=0

for file in $YAML_FILES; do
    YAML_COUNT=$((YAML_COUNT + 1))
    rel_path="${file#$ROOT_DIR/}"
    
    # Try Python YAML validation
    if command_exists python3; then
        if python3 -c "import yaml; yaml.safe_load(open('$file'))" 2>/dev/null; then
            echo -e "  ${GREEN}✓${NC} $rel_path"
        else
            echo -e "  ${RED}✗${NC} $rel_path"
            # Show the error
            python3 -c "import yaml; yaml.safe_load(open('$file'))" 2>&1 | head -5
            YAML_ERRORS=$((YAML_ERRORS + 1))
        fi
    elif command_exists python; then
        if python -c "import yaml; yaml.safe_load(open('$file'))" 2>/dev/null; then
            echo -e "  ${GREEN}✓${NC} $rel_path"
        else
            echo -e "  ${RED}✗${NC} $rel_path"
            python -c "import yaml; yaml.safe_load(open('$file'))" 2>&1 | head -5
            YAML_ERRORS=$((YAML_ERRORS + 1))
        fi
    else
        echo -e "  ${YELLOW}?${NC} $rel_path (no Python available for YAML check)"
        WARNINGS=$((WARNINGS + 1))
    fi
done

echo ""
echo "YAML files checked: $YAML_COUNT"
if [ $YAML_ERRORS -gt 0 ]; then
    echo -e "${RED}YAML errors: $YAML_ERRORS${NC}"
    ERRORS=$((ERRORS + YAML_ERRORS))
else
    echo -e "${GREEN}All YAML files valid${NC}"
fi
echo ""

# Step 2: OpenAPI validation with redocly
echo "Step 2: OpenAPI specification validation..."
echo "----------------------------------------------"

OPENAPI_FILE="$ROOT_DIR/beacon-node-oapi.yaml"

if [ ! -f "$OPENAPI_FILE" ]; then
    echo -e "${RED}✗ Main OpenAPI file not found: beacon-node-oapi.yaml${NC}"
    ERRORS=$((ERRORS + 1))
else
    # Try redocly first
    if command_exists npx; then
        echo "Using redocly CLI for validation..."
        if npx @redocly/cli lint "$OPENAPI_FILE" --skip-rule=operation-description --skip-rule=info-contact 2>&1; then
            echo -e "${GREEN}✓ OpenAPI spec valid (redocly)${NC}"
        else
            echo -e "${RED}✗ OpenAPI spec has issues (see above)${NC}"
            ERRORS=$((ERRORS + 1))
        fi
    # Try swagger-cli as fallback
    elif command_exists swagger-cli; then
        echo "Using swagger-cli for validation..."
        if swagger-cli validate "$OPENAPI_FILE" 2>&1; then
            echo -e "${GREEN}✓ OpenAPI spec valid (swagger-cli)${NC}"
        else
            echo -e "${RED}✗ OpenAPI spec has issues${NC}"
            ERRORS=$((ERRORS + 1))
        fi
    # Python-based validation as fallback
    elif command_exists python3; then
        echo "Using Python for basic OpenAPI validation..."
        python3 << 'EOF'
import yaml
import sys
import os

root_dir = os.environ.get('ROOT_DIR', '.')
openapi_file = os.path.join(root_dir, 'beacon-node-oapi.yaml')

try:
    with open(openapi_file) as f:
        spec = yaml.safe_load(f)
    
    # Basic structure checks
    errors = []
    
    if 'openapi' not in spec:
        errors.append("Missing 'openapi' version field")
    elif not spec['openapi'].startswith('3.'):
        errors.append(f"Expected OpenAPI 3.x, got {spec['openapi']}")
    
    if 'info' not in spec:
        errors.append("Missing 'info' section")
    elif 'title' not in spec['info']:
        errors.append("Missing 'info.title'")
    
    if 'paths' not in spec:
        errors.append("Missing 'paths' section")
    else:
        path_count = len(spec['paths'])
        print(f"  Found {path_count} path(s)")
    
    if 'components' in spec and 'schemas' in spec['components']:
        schema_count = len(spec['components']['schemas'])
        print(f"  Found {schema_count} schema(s)")
    
    if errors:
        for e in errors:
            print(f"  ERROR: {e}")
        sys.exit(1)
    else:
        print("  Basic OpenAPI structure valid")
        sys.exit(0)
        
except Exception as e:
    print(f"  ERROR: {e}")
    sys.exit(1)
EOF
        if [ $? -eq 0 ]; then
            echo -e "${GREEN}✓ OpenAPI spec basic structure valid${NC}"
        else
            echo -e "${RED}✗ OpenAPI spec has structural issues${NC}"
            ERRORS=$((ERRORS + 1))
        fi
    else
        echo -e "${YELLOW}⚠ No OpenAPI validator available (install with: npm install -g @redocly/cli)${NC}"
        WARNINGS=$((WARNINGS + 1))
    fi
fi
echo ""

# Step 3: Check file references
echo "Step 3: Checking $ref file references..."
echo "----------------------------------------------"

REF_ERRORS=0
if command_exists python3; then
    python3 << 'EOF'
import yaml
import os
import sys

root_dir = os.environ.get('ROOT_DIR', '.')
errors = []

def check_refs(obj, current_file, path=""):
    """Recursively check $ref values in YAML."""
    if isinstance(obj, dict):
        if '$ref' in obj:
            ref = obj['$ref']
            # Only check file references (not internal #/...)
            if not ref.startswith('#'):
                # Parse file path from ref
                if '#' in ref:
                    file_path = ref.split('#')[0]
                else:
                    file_path = ref
                
                # Resolve relative to current file's directory
                current_dir = os.path.dirname(current_file)
                full_path = os.path.normpath(os.path.join(current_dir, file_path))
                
                if not os.path.exists(full_path):
                    errors.append(f"{current_file}: broken $ref '{ref}' at {path}")
        
        for key, value in obj.items():
            check_refs(value, current_file, f"{path}.{key}")
    elif isinstance(obj, list):
        for i, item in enumerate(obj):
            check_refs(item, current_file, f"{path}[{i}]")

# Check all YAML files
for dirpath, _, filenames in os.walk(root_dir):
    for filename in filenames:
        if filename.endswith('.yaml'):
            filepath = os.path.join(dirpath, filename)
            try:
                with open(filepath) as f:
                    content = yaml.safe_load(f)
                    if content:
                        check_refs(content, filepath)
            except Exception as e:
                errors.append(f"{filepath}: failed to parse: {e}")

if errors:
    for e in errors:
        print(f"  ERROR: {e}")
    sys.exit(1)
else:
    print("  All file references valid")
    sys.exit(0)
EOF
    export ROOT_DIR
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ All $ref file references valid${NC}"
    else
        echo -e "${RED}✗ Some $ref references are broken${NC}"
        REF_ERRORS=1
        ERRORS=$((ERRORS + 1))
    fi
else
    echo -e "${YELLOW}⚠ Skipping $ref check (Python not available)${NC}"
    WARNINGS=$((WARNINGS + 1))
fi
echo ""

# Step 4: Check required files exist
echo "Step 4: Checking required files..."
echo "----------------------------------------------"

REQUIRED_FILES=(
    "beacon-node-oapi.yaml"
    "README.md"
    "IMPLEMENTATION_PLAN.md"
    "apis/payloads/submit.yaml"
    "apis/payloads/get.yaml"
    "apis/forkchoice/update.yaml"
    "apis/blobs/get.yaml"
    "apis/client/version.yaml"
    "apis/client/capabilities.yaml"
    "types/primitives.yaml"
    "types/forkchoice.yaml"
    "types/payload.yaml"
    "types/blobs.yaml"
    "types/bodies.yaml"
    "types/client.yaml"
    "params/index.yaml"
)

MISSING=0
for file in "${REQUIRED_FILES[@]}"; do
    full_path="$ROOT_DIR/$file"
    if [ -f "$full_path" ]; then
        echo -e "  ${GREEN}✓${NC} $file"
    else
        echo -e "  ${RED}✗${NC} $file (missing)"
        MISSING=$((MISSING + 1))
    fi
done

if [ $MISSING -gt 0 ]; then
    echo -e "${RED}Missing files: $MISSING${NC}"
    ERRORS=$((ERRORS + MISSING))
else
    echo -e "${GREEN}All required files present${NC}"
fi
echo ""

# Summary
echo "=============================================="
echo "Validation Summary"
echo "=============================================="

if [ $ERRORS -eq 0 ] && [ $WARNINGS -eq 0 ]; then
    echo -e "${GREEN}✓ All checks passed!${NC}"
    exit 0
elif [ $ERRORS -eq 0 ]; then
    echo -e "${YELLOW}⚠ Passed with $WARNINGS warning(s)${NC}"
    exit 0
else
    echo -e "${RED}✗ Failed with $ERRORS error(s) and $WARNINGS warning(s)${NC}"
    exit 1
fi
