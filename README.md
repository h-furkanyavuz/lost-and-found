# Campus Lost & Found – multi-cloud web application

A platform where students report lost or found belongings on campus, add a photo, search other people's reports, contact the person who posted, and mark an item as recovered.

| | |
|---|---|
| **Live app** | <https://kind-field-0e4aa820f.6.azurestaticapps.net/> |
| **Clouds** | Microsoft Azure + Amazon Web Services (+ Google Analytics 4) |

## Project Demonstration

[![Watch the Campus Lost & Found demonstration on YouTube](https://img.youtube.com/vi/zsxQsGuIfRc/maxresdefault.jpg)](https://youtu.be/zsxQsGuIfRc)

Click the image to watch the demonstration on YouTube (7 min 33 s). It shows the live application, the Azure and AWS resources behind it, the deployment pipeline, Google Analytics and the costs.

---

## 1. Features

- Sign in with a **Microsoft Entra ID** account (single tenant: the account must be a user or guest in the project's tenant)
- Create **lost** or **found** reports with a title, category, date, **location** and **description**
- Upload a **photo** – it goes straight to a private S3 bucket; an AWS Lambda creates a **thumbnail** and updates the report
- **Search** reports by keyword, type, category and status
- **Contact** the person who posted an item (contact details are only revealed on request to signed-in users)
- **Mark an item as recovered** (author only)
- **My reports** view

## 2. Architecture

```mermaid
flowchart LR
    user([Student's browser])

    subgraph Azure["Microsoft Azure"]
        entra["Entra ID<br/>app registration"]
        swa["Static Web Apps (Free)<br/>HTML/JS front end"]
        func["Azure Functions<br/>Flex Consumption<br/>REST API (Node 22)"]
        cosmos[("Cosmos DB for NoSQL<br/>free tier – reports")]
        kv["Key Vault<br/>cosmos-key, s3 keys,<br/>App Insights conn. string"]
        appi["Application Insights<br/>+ Log Analytics"]
    end

    subgraph AWS["Amazon Web Services"]
        s3[("S3 private bucket<br/>uploads/ · thumbnails/")]
        lambda["Lambda (Node 22)<br/>thumbnail generator"]
        sm["Secrets Manager<br/>Cosmos endpoint + key"]
        cw["CloudWatch Logs"]
    end

    ga["Google Analytics 4"]
    gh["GitHub Actions<br/>(OIDC to both clouds)"]

    user -- "1. sign in (MSAL)" --> entra
    user -- "2. static files" --> swa
    user -- "3. REST + Bearer token" --> func
    user -- "5. PUT photo / GET images<br/>(presigned URLs)" --> s3
    user -- "custom events" --> ga
    func -- "validate JWT (JWKS)" --> entra
    func -- "read/write reports" --> cosmos
    func -- "Key Vault references<br/>(managed identity)" --> kv
    func -- "4. presign URL<br/>(IAM user, least privilege)" --> s3
    func --> appi
    s3 -- "6. ObjectCreated event" --> lambda
    lambda -- "get secret" --> sm
    lambda -- "7. write thumbnail" --> s3
    lambda -- "8. update report (cross-cloud)" --> cosmos
    lambda --> cw
    gh -. "terraform apply / deploy" .-> Azure
    gh -. "terraform apply" .-> AWS
```

**Upload flow (the event-driven part):**

1. The browser creates the report: `POST /api/reports` → Azure Functions → Cosmos DB.
2. It asks for an upload URL: `POST /api/reports/{id}/upload-url`. The API checks that the caller owns the report and returns a **5-minute presigned S3 PUT URL** for `uploads/{reportId}/{uuid}.jpg`.
3. The browser uploads the file **directly to S3**; the API never handles the file.
4. S3 sends an **`ObjectCreated` event** to the Lambda (an event trigger, not HTTP).
5. The Lambda reads the Cosmos DB credentials from **AWS Secrets Manager**, makes a 400 px JPEG thumbnail, saves it under `thumbnails/`, and **patches the report in Azure Cosmos DB** (`image.status = "ready"`, `image.thumbnailKey`).
6. The front end polls the report and shows the thumbnail through a 15-minute presigned GET URL. The bucket itself stays private.

### Which component runs where, and why

| Component | Cloud / service | Why |
|---|---|---|
| Web interface | **Azure Static Web Apps** (Free) | Free global hosting with HTTPS, simple deploy from GitHub Actions, security headers via `staticwebapp.config.json`. |
| Authentication | **Microsoft Entra ID** app registration | Suits a campus, where students typically already have a Microsoft account. This deployment uses the project's own tenant. MSAL.js in the browser, JWT validation (signature, audience, issuer, scope) in the API. |
| Backend API | **Azure Functions – Flex Consumption** | Scales to zero, pay per execution with a monthly free grant on eligible subscriptions, managed identity for Key Vault and storage. |
| Database | **Azure Cosmos DB for NoSQL** (free tier) | First 1000 RU/s and 25 GB free for the lifetime of the account (one free-tier account per subscription); schemaless JSON suits reports; `patch` operations make the Lambda update cheap. |
| Secrets (Azure) | **Azure Key Vault** (RBAC) | Secret app settings contain only `@Microsoft.KeyVault(...)` references, resolved by the platform with the Function's managed identity. |
| Object storage | **AWS S3** (private, SSE, TLS-only policy) | Cheap and durable, presigned URLs let the browser upload directly, native event notifications to Lambda. |
| Serverless function | **AWS Lambda** (S3 event trigger) | Runs only when a photo is uploaded, free tier of 1M requests/month, scales to zero. |
| Secrets (AWS) | **AWS Secrets Manager** | Holds the Cosmos DB key the Lambda needs; the Lambda role may read only that one secret. |
| Monitoring | Application Insights + CloudWatch Logs | Short retention (30 days in Azure, 7 days in AWS) and a 0.1 GB daily cap in Azure keep the cost low. |
| Analytics | **Google Analytics 4** | Page views plus the custom events `login`, `report_created`, `upload_photo`, `search_reports`, `contact_poster`, `item_recovered`. |
| IaC | **Terraform**, one stack per cloud, remote state (Azure Storage / S3 with native locking) | `infra/azure`, `infra/aws`, `infra/entra`. |
| CI/CD | **GitHub Actions** with **OIDC** to Azure and AWS | No cloud credentials are stored in GitHub at all. |

### Deployment regions

| Resources | Region | Terraform variable |
|---|---|---|
| Azure general resources (resource group, Functions, Key Vault, storage, Log Analytics, Application Insights) | North Europe (`northeurope`) | `location` in `infra/azure` |
| Azure Cosmos DB | Sweden Central (`swedencentral`) | `cosmos_location` in `infra/azure` |
| Azure Static Web Apps | East US 2 (`eastus2`) | `swa_location` in `infra/azure` |
| AWS (S3, Lambda, Secrets Manager, CloudWatch Logs) | Europe (Stockholm) (`eu-north-1`) | `aws_region` in `infra/aws` |

Cosmos DB has its own region because North Europe and West Europe were capacity-restricted for the subscription used. Static Web Apps is offered in only a few regions, and North Europe is not one of them. The Terraform state storage is in North Europe (Azure) and Europe (Stockholm) (AWS).

### Deployed resource names

This deployment uses the name suffix `fyv612`.

| Cloud | Resource | Name |
|---|---|---|
| Azure | Resource group | `rg-lostfound-fyv612` |
| Azure | Static Web App | `swa-lostfound-fyv612` |
| Azure | Function App | `func-lostfound-fyv612` |
| Azure | Cosmos DB account | `cosmos-lostfound-fyv612` |
| Azure | Key Vault | `kv-lostfound-fyv612` |
| Azure | Function storage account | `stlfapifyv612` |
| Azure | Application Insights / Log Analytics | `appi-lostfound-fyv612` / `log-lostfound-fyv612` |
| AWS | S3 media bucket | `lostfound-media-fyv612` |
| AWS | Thumbnail Lambda | `lostfound-thumbnail-fyv612` |
| AWS | Secrets Manager secret | `lostfound/cosmos-fyv612` |

### How the two clouds talk to each other

- **Azure → AWS:** the Azure Function signs S3 URLs with a dedicated IAM user that may only `PutObject`/`GetObject` under `uploads/*` and `thumbnails/*`. Terraform creates its access key and writes it **directly into Azure Key Vault**.
- **AWS → Azure:** the Lambda updates the report document in Cosmos DB. Terraform reads the Cosmos endpoint and key from Azure and stores them in **AWS Secrets Manager**.

## 3. Repository layout

```
.github/workflows/   ci.yml (PR: tests + terraform plan), deploy.yml (main: apply + deploy), destroy.yml
api/                 Azure Functions API (Node 22, @azure/functions v4) + unit tests
lambdas/thumbnail/   S3-triggered Lambda (jimp + @azure/cosmos) + unit tests
frontend/            Vite + vanilla JS SPA, MSAL.js, GA4
infra/entra/         Terraform: Entra ID app registration (applied locally)
infra/azure/         Terraform: RG, Cosmos DB, Key Vault, Functions, Static Web App, monitoring
infra/aws/           Terraform: S3, Lambda, Secrets Manager, IAM, cross-cloud link
scripts/             one-time bootstrap for remote state, OIDC and budgets
SETUP.md             step-by-step guide: accounts, IDs and first deployment
```

## 4. Security

- **No secrets in code, in the repository or in plain app settings.** GitHub stores only *variables* (IDs and names); cloud access uses OIDC federation.
- Secrets in the Function app settings are Key Vault references only; the other settings are non-secret configuration. Its host storage uses its managed identity (`AzureWebJobsStorage__accountName`), so there is no connection string.
- The Static Web Apps deployment token is fetched at deploy time with the OIDC identity and masked in the logs. It is never stored.
- Every API endpoint except `/api/health` requires a valid Entra ID access token with the `access_as_user` scope. Only the author can upload a photo or close a report.
- The S3 bucket blocks all public access, enforces TLS and is encrypted. Objects are reachable only through short-lived presigned URLs.
- Least-privilege IAM: the Lambda may read `uploads/*`, write `thumbnails/*` and read one secret; the API's IAM user may only touch the two prefixes.
- Cosmos DB queries are parameterised. Input is validated and length-limited.
- Content-Security-Policy and other security headers are set on the front end.
- Terraform state is in private, encrypted, versioned storage that only the deploy identity and the project owner can access.

## 5. How to deploy

The full walkthrough is in **[SETUP.md](SETUP.md)**. The project is already deployed. These steps were followed:

1. Created the Azure, AWS and Google Analytics accounts.
2. Ran `scripts/bootstrap-azure.sh` and `scripts/bootstrap-aws.sh`. They create a **USD 5 budget alert** on each cloud, the remote state storage and the GitHub OIDC identities, and print the GitHub variables to set. GitHub's ID-based OIDC subjects were then added to both clouds by hand (SETUP.md, Step 5).
3. Ran `terraform apply` in `infra/entra` from a local machine to create the Entra ID app registration.
4. Created a GA4 property with a **Web Data Stream** and saved its measurement ID (`G-T2P16LTW15`) as the GitHub variable `GA_MEASUREMENT_ID`.
5. Added the remaining GitHub variables and merged to `main`. The **Deploy (main)** workflow ran:
   tests → `terraform apply` (Azure) → `terraform apply` (AWS) → deploy API → build and deploy front end.
6. Added `https://kind-field-0e4aa820f.6.azurestaticapps.net/` as a redirect URI in `infra/entra` and applied again, so sign-in is configured for the live site.

The environment stays online for grading. Afterwards, the **Destroy environment** workflow removes it ([SETUP.md](SETUP.md), Step 12).

Pipeline behaviour:

| Event | What runs |
|---|---|
| Pull request to `main` | API and Lambda unit tests, front-end build, `terraform fmt`/`validate`, `terraform plan` for Azure and AWS, posted as PR comments |
| Merge / push to `main` (changes to only `.md` files or `docs/` are skipped) | tests → `terraform apply` Azure → `terraform apply` AWS → deploy Functions (with a health check) → deploy Static Web App |
| Manual (`workflow_dispatch`) | **Deploy (main)**: same steps as a push to `main` |
| Manual (`workflow_dispatch`), confirmed by typing `destroy` | **Destroy environment** (`terraform destroy` AWS, then Azure) |

### Resources created outside Terraform (and why)

| Resource | Created by | Justification |
|---|---|---|
| Azure resource group `rg-lostfound-tfstate`, storage account `stlftfstatefyv612`, container `tfstate` | `scripts/bootstrap-azure.sh` | Terraform needs its remote state backend before it can run (chicken-and-egg). |
| S3 bucket for the AWS state, named `lostfound-tfstate-` plus the AWS account ID | `scripts/bootstrap-aws.sh` | Same reason: remote state for the AWS stack. |
| User-assigned managed identity `id-lostfound-github`, its federated credentials and role assignments | `scripts/bootstrap-azure.sh`; two ID-based federated credentials added by hand | This is the identity Terraform runs as. It must exist before the pipeline can log in. |
| IAM OIDC provider for GitHub and the role `lostfound-github-actions` | `scripts/bootstrap-aws.sh`; two ID-based subjects added to the trust policy by hand | Same reason: the deploy identity for AWS. |
| Budgets (USD 5) on Azure and AWS | bootstrap scripts | The assignment asks for them *before* anything is built. They also survive `terraform destroy`. |
| Entra ID app registration | Terraform (`infra/entra`), applied locally | It *is* Terraform with remote state. It is applied by a person because creating app registrations needs directory permissions the CI identity intentionally does not have. |
| Action group `Application Insights Smart Detection` | Azure, automatically | Azure adds it alongside Application Insights. It is not defined in the project's code. |
| GA4 property and Web Data Stream | Google Analytics UI | Not an Azure/AWS resource, and standard GA4 is free. |
| GitHub repository variables | GitHub UI or `gh` | Configuration of the pipeline itself. |

## 6. Cost

### Estimated cost

These figures are **estimates** from public list prices and the expected usage. They are not billing data. Prices vary by region and can change. The regions are listed in [section 2](#deployment-regions).

| Service | Pricing / free allowance | Expected usage | Est. monthly cost |
|---|---|---|---|
| Azure Static Web Apps | Free plan | 1 app | $0.00 |
| Azure Functions Flex Consumption | Free grant on eligible paid subscriptions: 250,000 executions + 100,000 GB-s per month | a few thousand requests | $0.00 |
| Cosmos DB | Free tier: first 1000 RU/s + 25 GB, one account per subscription | 400 RU/s shared, < 1 GB | $0.00 |
| Key Vault (Standard) | $0.03 per 10,000 operations | < 1,000 operations | < $0.01 |
| Storage (function package and state) | ~$0.02 per GB | < 100 MB | < $0.01 |
| Log Analytics / App Insights | First 5 GB per month free per billing account; capped at 0.1 GB/day | < 100 MB | $0.00 |
| S3 | ~$0.023 per GB, requests ~$0.005/1k | < 100 MB, < 1k requests | < $0.01 |
| Lambda | Free tier: 1M requests + 400,000 GB-s per month | < 1,000 invocations | $0.00 |
| Secrets Manager | $0.40 per secret per month + $0.05 per 10,000 API calls | 1 secret, < 1,000 calls | $0.40 |
| CloudWatch Logs | 5 GB per month free | < 10 MB, 7-day retention | $0.00 |
| Google Analytics 4 | Free (standard version) | — | $0.00 |
| **Estimated total** | | | **≈ $0.40 / month, well under the $30 limit** |

**Assumptions**

- **AWS Secrets Manager** is the main expected cost: **$0.40 per month for one secret, assuming no applicable credits**. AWS credits, if the account has them, may cover it.
- **Free allowances depend on eligibility and usage.** They can depend on the account or subscription type, the account's age, and what else runs in the same account. Usage above an allowance, or without one, is charged at the normal rate or deducted from available credits.
- **The hosting is not permanently free.** The Azure subscription is a free-trial subscription, whose credit expires after 30 days. To stay online after that, it must be upgraded to pay-as-you-go. The AWS account is on the AWS Free plan, which is also limited in time. After either change, usage outside the free allowances is billed.
- The $0.00 rows assume that the allowance applies and that usage stays within it. Cosmos DB depends on this most, because its 400 RU/s are provisioned around the clock and would be billed by the hour without the free tier.

### Actual cost

These are the real billing pages of both accounts on 13 December 2026, less than a day after the deployment. Billing data can appear a day or more after usage, so they are an early snapshot and not a full month's cost.

**Azure Cost Management**, December 2026: $0.00 accumulated cost and a $0.17 forecast for the month.

![Azure cost analysis](docs/cost-azure.png)

**AWS Cost Explorer**, 6 to 12 December 2026: $0.00. The application's AWS resources were deployed on 13 December (UTC), so this period ends just **before** the deployment and does not show the running cost of the project. The expected AWS cost is in the estimate above.

![AWS Billing / Cost Explorer](docs/cost-aws.png)

### Cost controls

- **USD 5 monthly budgets** on both clouds send e-mail alerts at 50% and 100% of actual cost, and when the forecast exceeds 100%. **These budgets are alerts, not spending caps:** they do not stop any resource or block further charges. Billing data is also delayed, so an alert can arrive after the money is spent.
- No always-on compute, NAT gateways or VMs.
- Log retention of 7 days (AWS) and 30 days (Azure), with a 0.1 GB daily cap in Azure.
- `terraform destroy` through the **Destroy environment** workflow after grading.

## 7. Future improvements

- Replace the API's IAM user and access key with **workload identity federation** (the Function's managed identity token exchanged through `AssumeRoleWithWebIdentity`), so there are no long-lived AWS keys at all.
- Separate **read-only plan identities** for pull requests and custom least-privilege policies instead of `PowerUserAccess`/`Contributor`.
- Image moderation (e.g. Amazon Rekognition) and EXIF/GPS stripping in the Lambda.
- Notifications (e-mail through Azure Communication Services) when someone wants to contact you, instead of revealing contact details.
- A staging environment with Terraform workspaces, and Playwright end-to-end tests in the pipeline.

## 8. Project Contributions

This is an individual project completed by one student. The sole student contributor was responsible for project planning, application development and integration, cloud infrastructure configuration, deployment, testing, and documentation.

AI-assisted development tools were used during the development process where applicable.

## 9. Running locally (optional)

```bash
# Run each block from the repository root.
# The example files contain sample values: replace them with those of your own deployment (see SETUP.md).

# API (needs Azure Functions Core Tools v4)
cd api && cp local.settings.example.json local.settings.json   # fill in values, never commit
npm install && npm start

# Front end
cd frontend && cp .env.example .env.local   # VITE_API_BASE_URL=http://localhost:7071/api
npm install && npm run dev                  # http://localhost:5173

# Tests
(cd api && npm ci && npm test) && (cd lambdas/thumbnail && npm ci && npm test)
```
