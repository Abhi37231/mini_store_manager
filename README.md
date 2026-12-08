# Mini Store Manager – Inventory, Billing & Customer Ledger System

A modern, cross-platform **Inventory, POS Billing & Customer Dues Management** application built with **Flutter**, **Material Design 3**, and **Firebase** for small grocery shops (*Kirana stores*) and local businesses.

> **Live Web App:** https://mini-store-manager.web.app  
> **Android APK (Releases):** https://github.com/Abhi37231/mini_store_manager/releases/latest  
> **GitHub Repository:** https://github.com/Abhi37231/mini_store_manager                                                                     
> **Demo Account:** Email:abhinandanyalamante33@gmail.com Pass:123456

---

## Problem Statement

Small shop owners often maintain product details, stock quantities, credit (*udhaar*) balances, and daily sales manually in paper notebooks. This is time-consuming, prone to calculation mistakes, makes it hard to spot low-stock items early, and creates friction when tracking pending customer dues.

**Mini Store Manager** brings product catalogs, live stock tracking, fast point-of-sale billing, thermal-style PDF invoices, customer dues ledgers, and real-time Cash/Online analytics into one clean app for both **Android** and **Web**.

---

## Key Features

### 1. Store Authentication & Settings
- **Extended Registration**: Captures Owner Name, Shop Name, Mobile Number, Email, and Password using Firebase Authentication.
- **Settings Page**: Update Shop Name, Owner Name, and Shop Mobile Number (updates the app header, sidebar, and all bills/PDFs live), change password with re-authentication, or sign out securely.

### 2. Responsive Dashboard & Privacy Controls
- **Real-Time KPIs**: Today's Sales, Total Transactions, Total Products, and Low / Out-of-Stock counts.
- **Payments Received (Cash & Online)**: Separate cards for **Online** and **Cash** collections (Today & All-Time), with tap-to-view customer payment lists.
- **Privacy Eye Toggle**: One-tap Eye button on the Dashboard banner and Sales Summary card to mask sensitive revenue and sales totals (`₹•••••`) from bystanders.
- **Responsive Design**: Bottom navigation bar on mobile Android and a persistent `NavigationRail` sidebar + multi-column dashboard on Web/Desktop.

### 3. Product & Inventory Management
- **Full CRUD & Search**: Add, edit, delete, and search products with form validation.
- **Grocery Categories & Units**: Supports units like `pcs`, `kg`, `g`, `L`, `ml`, `box`, `pack`, and `dozen`.
- **Decimal Stock Support**: Track and update fractional quantities (e.g., `0.5 kg`, `1.25 kg`).
- **Low-Stock Alerts**: Automatic low-stock warning banner and filters (**All**, **Low Stock**, **Out of Stock**), plus quick `-` / `+` or exact stock entry.

### 4. Point-of-Sale (POS) Billing & Sleek Bill Receipts
- **Mobile & Web POS**: Segmented *Add Items / Current Bill* workspace on mobile and a split-pane catalog + live invoice panel on Web.
- **Flexible Pricing & Tax**: Supports fractional quantities (`0.25`, `0.5`, `1`, `2`, `5` or custom), per-customer rate overrides (without changing catalog prices), per-item GST (`0%`, `3%`, `5%`, `12%`, `18%`), bill-level discounts, and extra GST.
- **Payment Status & Method**: Toggle **Paid / Unpaid** and **Cash / Online**; blocks **Unpaid** bills for anonymous *Walk-in Customer* entries and prompts to select/add a customer or mark paid.
- **Atomic Firestore Checkout**: Uses `FirebaseFirestore.runTransaction` to generate sequential bill numbers (`INV-001`, `INV-002`...), validate live stock to prevent overselling, deduct inventory, and save the bill atomically.
- **Sleek Bill Receipt + PDF**: Displays Shop Name, Shop Mobile, Email, Bill No, Date & Time, itemized table (`SN | Item | Qty | Price | Amt`), totals, and **Share PDF** / **Print** actions.

### 5. Customers & Dues Ledger
- **Customer Directory**: Stores customers in Firestore with duplicate name and mobile number checks, plus a searchable picker & inline add dialog during billing.
- **Pending Dues Tracking**: Displays Total Billed, Paid, and Pending dues per customer, with a **Pending Bills** filter.
- **Separate Dues Payment Bills (`PAY-001`)**: Customers paying partial or full dues (e.g., ₹500 out of ₹1,500) generate a dedicated **`PAY-001`** dues receipt without altering original purchase invoices—with immediate **Share PDF** and **Print** support.
- **Filtered Customer Statements**: Export or print multi-page Customer Statement PDFs filtered by bill type (**All Bills**, **Unpaid**, **Paid**, **Dues Paid**) and custom **From / To** date ranges.

### 6. Sales History
- Search bills by bill number, customer name, mobile number, or product name; filter by **All Sales**, **Today**, or **Last 7 Days**.
- Edit bills (customer details, payment status, Cash/Online, quantities, prices) or delete bills (with optional stock restoration), keeping inventory and customer ledgers synced.

---

## Technology Stack

- **Frontend**: Flutter (Material Design 3)
- **Language**: Dart (`sdk: ^3.13.5`)
- **Backend & Auth**: Firebase Authentication (`firebase_auth`)
- **Database**: Cloud Firestore (`cloud_firestore`)
- **PDF & Printing**: `pdf` & `printing`
- **Hosting & Distribution**: Firebase Hosting (Web) & GitHub Releases (Signed Android APK)

---

## Project Architecture

Clean separation between data models, Firebase services, reusable widgets, utilities, and feature screens:

```text
lib/
├── main.dart                                  # Firebase initialization & AuthGate
├── firebase_options.dart                      # Generated by FlutterFire CLI
├── models/
│   ├── cart_item.dart                         # Cart line item, custom rate & GST
│   ├── customer.dart                          # Customer directory model
│   ├── product.dart                           # Product model & low-stock helpers
│   ├── sale_transaction.dart                  # Bills, items & PaymentEntry models
│   └── store_profile.dart                     # Shop & owner profile model
├── services/
│   ├── auth_service.dart                      # Auth, registration & password change
│   ├── bill_pdf_service.dart                  # Sleek Bill & Statement PDF export/print
│   ├── billing_service.dart                   # Atomic checkout, edit/delete & PAY-xxx
│   ├── customer_service.dart                  # Customer CRUD & duplicate validation
│   ├── product_service.dart                   # Product & stock Firestore streams
│   └── store_profile_service.dart             # Live store profile stream & updates
├── screens/
│   ├── home_shell.dart                        # Responsive NavigationBar / NavigationRail
│   ├── auth/auth_screen.dart                  # Sign In & 5-field Store Registration
│   ├── billing/billing_screen.dart            # POS catalog, invoice & customer picker
│   ├── customers/customers_screen.dart        # Customer directory, ledger & statements
│   ├── dashboard/
│   │   ├── dashboard_screen.dart              # KPIs, Cash/Online cards & Eye privacy
│   │   └── payment_transactions_screen.dart   # Online/Cash customer payment list
│   ├── inventory/inventory_screen.dart        # Stock levels, filters & quick updates
│   ├── products/
│   │   ├── product_form_sheet.dart            # Add/Edit product with units & categories
│   │   └── products_screen.dart               # Searchable product catalog
│   ├── sales/
│   │   ├── edit_sale_sheet.dart               # Edit saved bills & payment status
│   │   └── sales_screen.dart                  # Searchable & filterable sales history
│   └── settings/settings_screen.dart          # Edit store profile, password & logout
├── widgets/
│   ├── empty_state.dart
│   ├── sleek_bill_receipt.dart                # On-screen receipt + PDF share/print
│   └── summary_card.dart
└── utils/
    ├── app_theme.dart                         # Material Design 3 theme & palette
    └── formatters.dart                        # Currency, quantity, date & time helpers
```

---

## Screenshots

> Add your screenshots inside a `screenshots/` folder at the repository root to display them here:

| Dashboard (Mobile) | Dashboard (Web) | Billing |
| :---: | :---: | :---: |
| ![Dashboard Mobile](screenshots/dashboard_mobile.png) | ![Dashboard Web](screenshots/dashboard_web.png) | ![Billing](screenshots/billing.png) |

| Sleek Bill Receipt | Customers Ledger | Sales History |
| :---: | :---: | :---: |
| ![Receipt](screenshots/receipt.png) | ![Customers](screenshots/customers.png) | ![Sales](screenshots/sales.png) |

---

## Running Locally on Another Computer

### Prerequisites
- Flutter SDK (`flutter doctor` passing)
- Android Studio / Android Emulator (or Chrome for Web)
- A Firebase project with **Email/Password Authentication** and **Cloud Firestore** enabled

### Setup Steps
1. **Clone the repository**:
   ```bash
   git clone https://github.com/Abhi37231/mini_store_manager.git
   cd mini_store_manager
   ```
2. **Install dependencies**:
   ```bash
   flutter pub get
   ```
3. **Link your Firebase project** *(optional if reconfiguring for a new Firebase project)*:
   ```bash
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
4. **Run the app**:
   ```bash
   flutter run          # Android
   flutter run -d chrome # Web
   ```
5. **Run static checks & tests**:
   ```bash
   flutter analyze
   flutter test
   ```

---

## Firestore Security Rules

In **Firebase Console → Firestore Database → Rules**, ensure each authenticated store owner can only access their own `users/{userId}` data:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{userId}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
  }
}
```
