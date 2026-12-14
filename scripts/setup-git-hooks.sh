#!/bin/bash
# Установка git hooks для автоматических проверок перед коммитом.
# 
# Запуск:
#   bash scripts/setup-git-hooks.sh

set -e

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOOKS_DIR="$REPO_ROOT/.git/hooks"

echo "=== Setup Git Hooks ==="
echo

# Проверка, что мы в git-репозитории
if [ ! -d "$HOOKS_DIR" ]; then
    echo "✗ Error: .git/hooks directory not found"
    echo "  Are you in a git repository?"
    exit 1
fi

# Создание pre-commit hook
PRE_COMMIT_HOOK="$HOOKS_DIR/pre-commit"

echo "Creating pre-commit hook..."

cat > "$PRE_COMMIT_HOOK" << 'EOF'
#!/bin/bash
# Pre-commit hook: автоматические проверки безопасности и быстрые тесты

echo "🔍 Running pre-commit checks..."
echo

# Проверка зависимостей
echo "1. Checking dependencies for vulnerabilities..."
npm audit --omit=dev
if [ $? -ne 0 ]; then
    echo "✗ npm audit failed - fix vulnerabilities before committing"
    exit 1
fi
echo "✓ No vulnerabilities found"
echo

# Проверка версий runtime
echo "2. Checking runtime versions..."
node scripts/check-runtime-versions.js
if [ $? -ne 0 ]; then
    echo "⚠ Warning: runtime version check failed, but allowing commit"
    echo "  Please update your runtime versions"
fi
echo

# Быстрые тесты
echo "3. Running quick tests..."
npm run test:quick
if [ $? -ne 0 ]; then
    echo "✗ Tests failed - fix them before committing"
    exit 1
fi
echo

echo "✓ All pre-commit checks passed"
exit 0
EOF

chmod +x "$PRE_COMMIT_HOOK"

echo "✓ pre-commit hook created: $PRE_COMMIT_HOOK"
echo

# Создание pre-push hook (более строгие проверки)
PRE_PUSH_HOOK="$HOOKS_DIR/pre-push"

echo "Creating pre-push hook..."

cat > "$PRE_PUSH_HOOK" << 'EOF'
#!/bin/bash
# Pre-push hook: полные проверки перед отправкой на сервер

echo "🔍 Running pre-push checks..."
echo

# Полный набор тестов
echo "1. Running full test suite..."
npm test
if [ $? -ne 0 ]; then
    echo "✗ Tests failed - fix them before pushing"
    exit 1
fi
echo

# Проверка зависимостей
echo "2. Checking dependencies..."
npm audit --omit=dev
if [ $? -ne 0 ]; then
    echo "✗ npm audit failed"
    exit 1
fi
echo

echo "✓ All pre-push checks passed"
exit 0
EOF

chmod +x "$PRE_PUSH_HOOK"

echo "✓ pre-push hook created: $PRE_PUSH_HOOK"
echo

echo "=== Git hooks installed successfully ==="
echo
echo "Hooks installed:"
echo "  - pre-commit: security check + quick tests (~10 sec)"
echo "  - pre-push: full tests + audit (~30 sec)"
echo
echo "To bypass hooks (not recommended):"
echo "  git commit --no-verify"
echo "  git push --no-verify"
echo
echo "To remove hooks:"
echo "  rm $HOOKS_DIR/pre-commit"
echo "  rm $HOOKS_DIR/pre-push"
echo
