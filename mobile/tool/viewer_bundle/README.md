# Viewer bundle

`assets/viewer/viewer.html` is a self-contained page (three.js 0.187.0, MIT, plus
`OrbitControls` and `GLTFLoader`) that the in-app viewer loads into a WebView.
It needs no network access.

Rebuild (Node 18+):

    npm init -y && npm i three esbuild
    npx esbuild main.js --bundle --minify --format=iife --legal-comments=none --outfile=out.js

Then inline `out.js` into a `<script>` tag of `viewer.html` (replace any
`</script` inside it with `<\/script`).

## License notice

three.js is MIT licensed, so the notice must ship with the bundle. The build uses
--legal-comments=none, so keep these when rebuilding:

- ssets/viewer/LICENSE-three.txt (copy 
ode_modules/three/LICENSE, declared in pubspec.yaml).
- The banner comment right after <!doctype html> in iewer.html. Update the three.js
  version in it when upgrading.
