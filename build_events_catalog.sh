set -euo pipefail
rm -rf events_catalog
cp -R events_catalog_template events_catalog
ruby -r "./build_events_catalog.rb" -e "BuildEventsCatalog.new.call"
cd events_catalog
npm ci
npm run build
