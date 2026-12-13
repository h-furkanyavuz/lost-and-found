# Campus Lost & Found – multi-cloud web application

A platform where students report lost or found belongings on campus, add a photo, search other people's reports, contact the person who posted, and mark an item as recovered.

| | |
|---|---|
| **Live app** | `<!-- TODO: https://<your-static-web-app>.azurestaticapps.net -->` |
| **Demo video (≤ 10 min)** | `<!-- TODO: YouTube (unlisted) / OneDrive / Google Drive link -->` |
| **Clouds** | Microsoft Azure + Amazon Web Services (+ Google Analytics 4) |

---

## 1. Features

- Sign in with a **Microsoft Entra ID** (university) account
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
| Authentication | **Microsoft Entra ID** app registration | Students already have a university Microsoft account; MSAL.js in the browser, JWT validation (signature, audience, issuer, scope) in the API. |
| Backend API | **Azure Functions – Flex Consumption** | Scales to zero, pay per execution with a monthly free grant, managed identity for Key Vault and storage, close to Cosmos DB. |
| Database | **Azure Cosmos DB for NoSQL** (free tier) | 1000 RU/s and 25 GB free forever; schemaless JSON suits reports; `patch` operations make the Lambda update cheap. |
| Secrets (Azure) | **Azure Key Vault** (RBAC) | App settings only contain `@Microsoft.KeyVault(...)` references, resolved by the platform with the Function's managed identity. |
| Object storage | **AWS S3** (private, SSE, TLS-only policy) | Cheap and durable, presigned URLs let the browser upload directly, native event notifications to Lambda. |
| Serverless function | **AWS Lambda** (S3 event trigger) | Runs only when a photo is uploaded, free tier of 1M requests/month, scales to zero. |
| Secrets (AWS) | **AWS Secrets Manager** | Holds the Cosmos DB key the Lambda needs; the Lambda role may read only that one secret. |
| Monitoring | Application Insights + CloudWatch Logs | Short retention and a daily cap to stay free. |
| Analytics | **Google Analytics 4** | Page views plus the custom events `login`, `report_created`, `upload_photo`, `search_reports`, `contact_poster`, `item_recovered`. |
| IaC | **Terraform**, one stack per cloud, remote state (Azure Storage / S3 with native locking) | `infra/azure`, `infra/aws`, `infra/entra`. |
| CI/CD | **GitHub Actions** with **OIDC** to Azure and AWS | No cloud credentials are stored in GitHub at all. |

**How the two clouds talk to each other**

- **Azure → AWS:** the Azure Function signs S3 URLs with a dedicated IAM user that may only `PutObject`/`GetObject` under `uploads/*` and `thumbnails/*`. Terraform creates its access key and writes it **directly into Azure Key Vault**.
- **AWS → Azure:** the Lambda updates the report document in Cosmos DB. Terraform reads the Cosmos endpoint and key from Azure and stores them in **AWS Secrets Manager**.

## 3. Repository layout

```
.github/workflows/   ci.yml (PR: tests + terraform plan), deploy.yml (main: apply + deploy), destroy.yml
api/                 Azure Functions API (Node 22, @azure/functions v4) + unit tests
lambdas/thumbnail/   S3-triggered Lambda (jimp + @azure/cosmos) + unit tests
frontend/            Vite + vanilla JS SPA, MSAL.js, GA4
infra/entra/         Terraform: Entra ID app registration (applied once, locally)
infra/azure/         Terraform: RG, Cosmos DB, Key Vault, Functions, Static Web App, monitoring
infra/aws/           Terraform: S3, Lambda, Secrets Manager, IAM, cross-cloud link
scripts/             one-time bootstrap for remote state, OIDC and budgets
SETUP.md             step-by-step guide: accounts, IDs and first deployment
```

## 4. Security

- **No secrets in code, in the repository or in plain app settings.** GitHub stores only *variables* (IDs and names); cloud access uses OIDC federation.
- Function app settings hold Key Vault references only. Its host storage uses its managed identity (`AzureWebJobsStorage__accountName`), so there is no connection string.
- The Static Web Apps deployment token is fetched at deploy time with the OIDC identity and masked in the logs. It is never stored.
- Every API endpoint except `/api/health` requires a valid Entra ID access token with the `access_as_user` scope. Only the author can upload a photo or close a report.
- The S3 bucket blocks all public access, enforces TLS and is encrypted. Objects are reachable only through short-lived presigned URLs.
- Least-privilege IAM: the Lambda may read `uploads/*`, write `thumbnails/*` and read one secret; the API's IAM user may only touch the two prefixes.
- Cosmos DB queries are parameterised. Input is validated and length-limited.
- Content-Security-Policy and other security headers are set on the front end.
- Terraform state is in private, encrypted, versioned storage that only the deploy identity and the team can access.

## 5. How to deploy

The full walkthrough is in **[SETUP.md](SETUP.md)**. In short:

1. Create the accounts and a **USD 5 budget alert** on each cloud (the bootstrap scripts do this).
2. `scripts/bootstrap-azure.sh` and `scripts/bootstrap-aws.sh` create the remote state storage and the GitHub OIDC identities, and print the GitHub variables to set.
3. `infra/entra`: `terraform apply` once from your machine to create the Entra ID app registration.
4. Create a GA4 property and copy its measurement ID.
5. Add the GitHub variables, push to `main`, and the **Deploy** workflow runs:
   `terraform apply` (Azure) → `terraform apply` (AWS) → deploy API → build and deploy front end.
6. Add the Static Web App URL as a redirect URI in `infra/entra` and apply again.
7. After the demo, run the **Destroy environment** workflow.

Pipeline behaviour:

| Event | What runs |
|---|---|
| Pull request to `main` | API and Lambda unit tests, front-end build, `terraform fmt`/`validate`, `terraform plan` for Azure and AWS, posted as PR comments |
| Merge / push to `main` | tests → `terraform apply` Azure → `terraform apply` AWS → deploy Functions (with a health check) → deploy Static Web App |
| Manual (`workflow_dispatch`) | **Destroy environment** (`terraform destroy` AWS, then Azure) |

### Resources created outside Terraform (and why)

| Resource | Created by | Justification |
|---|---|---|
| Azure resource group `rg-lostfound-tfstate`, storage account `stlftfstate<suffix>`, container `tfstate` | `scripts/bootstrap-azure.sh` | Terraform needs its remote state backend before it can run (chicken-and-egg). |
| S3 bucket `lostfound-tfstate-<account-id>` | `scripts/bootstrap-aws.sh` | Same reason: remote state for the AWS stack. |
| User-assigned managed identity `id-lostfound-github`, its federated credentials and role assignments | `scripts/bootstrap-azure.sh` | This is the identity Terraform runs as. It must exist before the pipeline can log in. |
| IAM OIDC provider for GitHub and the role `lostfound-github-actions` | `scripts/bootstrap-aws.sh` | Same reason: the deploy identity for AWS. |
| Budgets (USD 5) on Azure and AWS | bootstrap scripts | The assignment asks for them *before* anything is built. They also survive `terraform destroy`. |
| Entra ID app registration | Terraform (`infra/entra`), applied locally | It *is* Terraform with remote state. It is applied by a person because creating app registrations needs directory permissions the CI identity intentionally does not have. |
| GA4 property and web data stream | Google Analytics UI | Not an Azure/AWS resource, and it is free. |
| GitHub repository variables | GitHub UI or `gh` | Configuration of the pipeline itself. |

## 6. Cost

All services use free tiers or scale to zero. Regions: North Europe (Azure), Sweden Central (Cosmos DB), East US 2 (Static Web Apps), eu-north-1 (AWS).

| Service | Pricing / free allowance | Expected usage | Est. monthly cost |
|---|---|---|---|
| Azure Static Web Apps | Free plan | 1 app | $0.00 |
| Azure Functions Flex Consumption | Monthly free grant (on-demand executions and GB-s) | a few thousand requests | $0.00 |
| Cosmos DB | Free tier: 1000 RU/s + 25 GB | 400 RU/s shared, < 1 GB | $0.00 |
| Key Vault (Standard) | $0.03 per 10,000 operations | < 1,000 operations | < $0.01 |
| Storage (function package and state) | ~$0.02 per GB | < 100 MB | < $0.01 |
| Log Analytics / App Insights | first 5 GB free, capped at 0.1 GB/day | < 100 MB | $0.00 |
| S3 | ~$0.023 per GB, requests ~$0.005/1k | < 100 MB, < 1k requests | < $0.01 |
| Lambda | 1M requests + 400,000 GB-s free every month | < 1,000 invocations | $0.00 |
| Secrets Manager | $0.40 per secret per month (30-day free trial) | 1 secret | ≤ $0.40 |
| CloudWatch Logs | 5 GB free | < 10 MB, 7-day retention | $0.00 |
| Google Analytics 4 | free | — | $0.00 |
| **Total** | | | **≈ $0.40 / month, well under the $30 limit** |

**Actual cost screenshot:**

<!-- TODO: add screenshots after the project has run for a few days -->
![Azure cost analysis](docs/cost-azure.png)
![AWS Billing / Cost Explorer](docs/cost-aws.png)

Cost controls: $5 budget alerts on both accounts, no always-on compute, no NAT gateways or VMs, log retention of 7–30 days with daily caps, and `terraform destroy` after the recording.

## 7. What we would improve

- Replace the API's IAM user and access key with **workload identity federation** (the Function's managed identity token exchanged through `AssumeRoleWithWebIdentity`), so there are no long-lived AWS keys at all.
- Separate **read-only plan identities** for pull requests and custom least-privilege policies instead of `PowerUserAccess`/`Contributor`.
- Image moderation (e.g. Amazon Rekognition) and EXIF/GPS stripping in the Lambda.
- Notifications (e-mail through Azure Communication Services) when someone wants to contact you, instead of revealing contact details.
- A staging environment with Terraform workspaces, and Playwright end-to-end tests in the pipeline.

## 8. Team and contributions

<!-- TODO: fill in -->
| Member | Contribution |
|---|---|
| `<Name 1>` | e.g. Azure Terraform stack, Functions API, Entra ID authentication |
| `<Name 2>` | e.g. AWS Terraform stack, thumbnail Lambda, S3 integration |
| `<Name 3>` | e.g. Front end, GA4 events, CI/CD workflows, README and video |

## 9. Running locally (optional)

```bash
# API (needs Azure Functions Core Tools v4)
cd api && cp local.settings.example.json local.settings.json   # fill in values, never commit
npm install && npm start

# Front end
cd frontend && cp .env.example .env.local   # VITE_API_BASE_URL=http://localhost:7071/api
npm install && npm run dev                  # http://localhost:5173

# Tests
(cd api && npm test) && (cd lambdas/thumbnail && npm test)
```
