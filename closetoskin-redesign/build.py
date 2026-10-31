#!/usr/bin/env python3
"""Static site generator for the Closetoskin redesign (version 4).

Reads data/catalog.json (a snapshot of the live store's /products.json plus the per-product
material field) and writes a fast, SEO-ready static site to dist/. The code lives in cts/;
CONTRACTS.md describes how the modules fit together.

    python3 build.py                 # production build (canonical = SITE_URL)
    NOINDEX=1 python3 build.py       # adds noindex to every page
    python3 preview.py               # private review copy (demo checkout, inlined assets)
"""
import shutil

from cts import config as C
from cts import assets, shell, data
from cts import home, collections, product, pages, search, checkout


def main():
    if C.DIST.exists():
        shutil.rmtree(C.DIST)
    C.DIST.mkdir()
    products, best = data.load_catalog()
    shell.set_counts(products)
    assets.versions()
    assets.build_assets(products, best)
    home.build(products, best)
    collections.build(products, best)
    product.build(products, best)
    pages.build(products, best)
    search.build(products, best)
    if C.DEMO_CHECKOUT:
        checkout.build(products, best)
    assets.write_sitemap()
    print(f"built {len(shell.SITEMAP)} indexable pages -> {C.DIST}")


if __name__ == "__main__":
    main()
