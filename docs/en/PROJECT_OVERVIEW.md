# Project Overview

> **Turkish Version / Türkçe Versiyon:** [Projeye Genel Bakış (../tr/PROJECT_OVERVIEW.md)](../tr/PROJECT_OVERVIEW.md)

## Business context
A distribution company sells products from multiple warehouses. Customers have addresses in cities/countries. Products belong to a hierarchical category and brand, may have multiple suppliers, have current prices and historical price changes. Orders are created by employees and fulfilled from a selected warehouse. Stock movements provide an auditable inventory ledger. Payments, shipments and returns support operational and analytical reporting.

## Core domain boundaries
- Master data: countries, cities, customers, addresses, categories, brands, products, suppliers, warehouses, departments, employees.
- Procurement relationship: product-supplier.
- Inventory: stock balance + stock movement ledger.
- Sales: orders + order lines.
- Settlement/fulfilment: payments + shipments + returns.
- Audit: product price history.

## Modeling expectations
- Use surrogate integer keys (`int IDENTITY`) unless a documented reason supports another key.
- Use natural-key uniqueness where meaningful (e.g. country code, SKU, warehouse code, customer code).
- Store order-line unit price and discount snapshot so historical sales are not recalculated from today's product price.
- Define whether `StokHareketleri` is the authoritative ledger and how it reconciles to `Stoklar`.
- Avoid deleting referenced master data; use active/status flags for lifecycle.
- Model order and shipment/payment statuses with CHECK constraints or lookup-free constrained values, documenting allowed states.

## Critical relationships
- Ulkeler 1—N Sehirler
- Sehirler 1—N Musteriler (optional depending on chosen customer address model)
- Musteriler 1—N MusteriAdresleri
- Kategoriler 1—N Kategoriler via UstKategoriID
- Kategoriler 1—N Urunler; Markalar 1—N Urunler
- Urunler N—N Tedarikciler via UrunTedarikci
- Depolar N—N Urunler via Stoklar
- Stoklar 1—N StokHareketleri (or movement references warehouse/product directly)
- Departmanlar 1—N Calisanlar; Calisanlar 1—N Calisanlar via YoneticiID
- Musteriler 1—N Siparisler; Depolar 1—N Siparisler; Calisanlar 1—N Siparisler
- Siparisler 1—N SiparisDetaylari
- Siparisler 1—N Odemeler / Kargolar / Iadeler
- Urunler 1—N FiyatGecmisi

The Architect must turn these into a full ERD/relationship matrix and resolve optionality and delete behavior before DDL.
