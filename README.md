# Undercroft

A solo roguelite that runs in a browser. Play it at https://teebadooba.github.io/undercroft/ or open index.html from a copy of this folder.

Progress is kept in the browser. Save file, on the first screen, exports it as a file or as text to copy, and imports either.

Tests: `node --test test/rules.test.cjs`, and with Playwright `NODE_PATH=$(npm root -g) node test/page.save.cjs` (also page.smoke.cjs, page.more.cjs and page.look.cjs).
