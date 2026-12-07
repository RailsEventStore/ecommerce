set -euo pipefail
rm -rf events_catalog
cp -R events_catalog_template events_catalog
ruby -r "./build_events_catalog.rb" -e "BuildEventsCatalog.new.call"
cd events_catalog
if [[ -n "${NPM_VERSION:-}" && "$(npm --version)" != "$NPM_VERSION" ]]; then
  npm install --global "npm@$NPM_VERSION"
fi
echo "Installing EventCatalog dependencies with npm $(npm --version) on Node $(node --version)"
npm ci
npm run build
