# Setup guide – accounts, IDs and the first deployment

This guide fills in every blank the project needs. You will **not** create a single API key or password that goes into GitHub: GitHub logs in to Azure and AWS with **OIDC**. The values you collect are IDs and names, stored as GitHub **variables**.

Time needed: about 1–1.5 hours the first time.

---

## Step 0 – Install the tools (Windows)

Open **PowerShell** and run:

```powershell
winget install --id Git.Git -e                 # already installed on your PC
winget install --id OpenJS.NodeJS.LTS -e       # Node 22+ (you have Node 26, which also works)
winget install --id Hashicorp.Terraform -e
winget install --id Microsoft.AzureCLI -e
winget install --id Amazon.AWSCLI -e
winget install --id GitHub.cli -e              # optional, but it sets the GitHub variables for you
```

Close and reopen the terminal afterwards. Check with `terraform -version`, `az version`, `aws --version` and `gh --version`.

> The bootstrap scripts are **bash** scripts. On Windows, run them in **Git Bash** (Start menu → "Git Bash"), which comes with Git.

---

## Step 1 – Create the accounts

### 1a. GitHub
1. Sign in or sign up at <https://github.com>.
2. Create a new repository, e.g. `lost-and-found`. It can be **public**, or **private** and shared with the instructor (*Settings → Collaborators*).
3. Optional but recommended: *Settings → Code security* → enable **Secret scanning** and **Push protection**.
4. Your repository name in `owner/repo` form (e.g. `jane-doe/lost-and-found`) is your **`GITHUB_REPO`**.

### 1b. Microsoft Azure
1. Go to <https://azure.microsoft.com/free/students> and sign up with your **university e-mail**. You get **USD 100 credit** without a credit card. If you are not eligible, use the normal free account at <https://azure.microsoft.com/free>.
2. Sign in from the terminal:
   ```bash
   az login
   az account list -o table          # find your subscription
   az account set --subscription "<subscription name or id>"
   ```

### 1c. Amazon Web Services
1. Go to <https://aws.amazon.com/free> → **Create a free account**. A card is required for verification; choose the **Free plan** if offered.
2. Sign in to the console as the root user, open **IAM → Security credentials** and **enable MFA** on the root account.
3. Create an administrator for the command line. Use one of these:
   - **Simplest:** IAM → Users → *Create user* `admin-cli` → *Attach policies directly* → `AdministratorAccess` → create. Open the user → *Security credentials* → *Create access key* → "Command Line Interface". Then:
     ```bash
     aws configure          # paste the key id + secret, region: eu-north-1, output: json
     ```
     This key stays **only on your computer** (`~/.aws/credentials`). Never put it in the repository. Delete it when the project is finished.
   - **More secure:** with AWS CLI ≥ 2.32, run `aws login` and sign in through the browser. No access key is needed.
4. Check it works: `aws sts get-caller-identity`

### 1d. Google Analytics 4 → **`GA_MEASUREMENT_ID`**
1. Go to <https://analytics.google.com> → *Start measuring*.
2. Account name: `Lost and Found`. Property name: `Lost and Found web`. Pick your time zone and currency.
3. Choose platform **Web**. Website URL: use `example.azurestaticapps.net` for now (you can edit it later). Stream name: `web`.
4. Copy the **Measurement ID** (`G-XXXXXXXXXX`). This is **`GA_MEASUREMENT_ID`**. It is not a secret.
5. Optional: *Admin → Events* → after the first upload, mark `upload_photo` as a **key event**.

---

## Step 2 – Choose your suffix → **`NAME_SUFFIX`**

Azure and AWS need globally unique names. Choose **3–8 lowercase letters or digits**, for example your initials plus a number: `jd7421`. All resources get names like `func-lostfound-jd7421` and `lostfound-media-jd7421`.

---

## Step 3 – Put the code on GitHub

From the project folder (`Found the Lost`) in Git Bash:

```bash
git init -b main
git add .
git status            # make sure no .env, local.settings.json, *.tfstate or backend-*.hcl is listed
git commit -m "Initial commit: Lost & Found multi-cloud app"
git remote add origin https://github.com/<owner>/<repo>.git
git push -u origin main
```

The first push starts the **Deploy** workflow, which will fail because the variables are not set yet. That is expected.

---

## Step 4 – Bootstrap Azure (budget, state storage, OIDC identity)

In **Git Bash**, after `az login`:

```bash
cd "/c/Users/justf/Desktop/Found the Lost"
gh auth login        # optional: lets the script set the GitHub variables for you

GITHUB_REPO=<owner>/<repo> NAME_SUFFIX=<suffix> BUDGET_EMAIL=<your e-mail> \
  ./scripts/bootstrap-azure.sh
```

The script creates the **USD 5 budget alert**, the Terraform state storage account, the managed identity `id-lostfound-github` with federated credentials for `main` and pull requests, and its roles. At the end it prints:

| Variable | Example |
|---|---|
| `AZURE_CLIENT_ID` | `1b2c…` (client id of the managed identity) |
| `AZURE_TENANT_ID` | `72f9…` |
| `AZURE_SUBSCRIPTION_ID` | `a1b2…` |
| `TFSTATE_RESOURCE_GROUP` | `rg-lostfound-tfstate` |
| `TFSTATE_STORAGE_ACCOUNT` | `stlftfstate<suffix>` |
| `NAME_SUFFIX` | `<suffix>` |

If the budget step prints a warning (some student subscriptions don't allow budgets through the API), create the budget by hand: portal → **Cost Management → Budgets → + Add** → monthly, USD 5, alerts at 50% and 100% to your e-mail.

---

## Step 5 – Bootstrap AWS (budget, state bucket, OIDC role)

```bash
GITHUB_REPO=<owner>/<repo> BUDGET_EMAIL=<your e-mail> AWS_REGION=eu-north-1 \
  ./scripts/bootstrap-aws.sh
```

It prints:

| Variable | Example |
|---|---|
| `AWS_ROLE_ARN` | `arn:aws:iam::123456789012:role/lostfound-github-actions` |
| `AWS_REGION` | `eu-north-1` |
| `TFSTATE_S3_BUCKET` | `lostfound-tfstate-123456789012` |

AWS asks you to confirm the budget e-mail subscription. Click the link in the e-mail.

---

## Step 6 – Create the Entra ID app registration → **`ENTRA_CLIENT_ID`**, **`ENTRA_TENANT_ID`**

This is Terraform with remote state, applied once from your computer with your own `az login`:

```bash
cd infra/entra
cp terraform.tfvars.example terraform.tfvars      # keep only http://localhost:5173/ for now
terraform init -backend-config=../backend-azure.hcl -backend-config="key=entra.tfstate"
terraform apply
terraform output
```

Copy `client_id` → **`ENTRA_CLIENT_ID`** and `tenant_id` → **`ENTRA_TENANT_ID`**. The tenant ID is normally the same as `AZURE_TENANT_ID`.

> **"Insufficient privileges" error?** Your university may block students from registering apps. Options:
> (a) ask IT for the "Application Developer" role, or
> (b) create your own free tenant: portal → **Microsoft Entra ID → Manage tenants → + Create** (Workforce). Then `az login --tenant <new-tenant-id> --allow-no-subscriptions`, run Step 6 again, and add test users in that tenant (*Users → New user*) to sign in during the demo. The Azure subscription can stay where it is.

---

## Step 7 – Add the GitHub variables

GitHub → your repo → **Settings → Secrets and variables → Actions → Variables tab → New repository variable**. If `gh` was logged in, the scripts already set the first nine. Make sure all of these exist:

| Variable | Where it comes from |
|---|---|
| `AZURE_CLIENT_ID` | Step 4 |
| `AZURE_TENANT_ID` | Step 4 |
| `AZURE_SUBSCRIPTION_ID` | Step 4 |
| `TFSTATE_RESOURCE_GROUP` | Step 4 |
| `TFSTATE_STORAGE_ACCOUNT` | Step 4 |
| `NAME_SUFFIX` | Step 2 |
| `AWS_ROLE_ARN` | Step 5 |
| `AWS_REGION` | Step 5 (`eu-north-1`) |
| `TFSTATE_S3_BUCKET` | Step 5 |
| `ENTRA_CLIENT_ID` | Step 6 |
| `ENTRA_TENANT_ID` | Step 6 |
| `GA_MEASUREMENT_ID` | Step 1d |

Optional variables, only if you hit the problems in the troubleshooting section:

| Variable | Default | Use when |
|---|---|---|
| `AZURE_LOCATION` | `northeurope` | Your subscription only allows some regions |
| `AZURE_COSMOS_LOCATION` | `swedencentral` | Cosmos DB says the region has no capacity |
| `AZURE_SWA_LOCATION` | `eastus2` | Must be one of westeurope, eastus2, centralus, westus2, eastasia |
| `COSMOS_FREE_TIER` | `true` | Set to `false` if the free tier is already used in your subscription (uses serverless, still cents) |

With `gh`, you can set any variable like this: `gh variable set GA_MEASUREMENT_ID -b G-XXXXXXXXXX`

**No GitHub *secrets* are needed.**

---

## Step 8 – First deployment

GitHub → **Actions → Deploy (main) → Run workflow**. It takes about 10–15 minutes:

1. Tests
2. `terraform apply` Azure (Cosmos DB takes the longest)
3. `terraform apply` AWS (reads Cosmos DB, writes the S3 keys into Key Vault)
4. Deploy API and run `/api/health`
5. Build and upload the front end

The job summary shows the URL, e.g. `https://nice-sand-0a1b2c3d4.azurestaticapps.net`.

---

## Step 9 – Allow sign-in from the deployed site

Edit `infra/entra/terraform.tfvars`:

```hcl
spa_redirect_uris = [
  "http://localhost:5173/",
  "https://nice-sand-0a1b2c3d4.azurestaticapps.net/",   # your URL, with the trailing slash
]
```

Then run `terraform apply` in `infra/entra`. Also update the GA4 data stream URL (*Admin → Data streams*) and the **Live app** line at the top of `README.md`.

Open the site → **Sign in** → accept the consent prompt → create a report with a photo. A few seconds later the thumbnail appears: the Lambda ran on AWS and updated Cosmos DB on Azure.

---

## Step 10 – What to show in the demo video

| Part | Where to click |
|---|---|
| Entra sign-in | The site → *Sign in with Microsoft* |
| Feature using the database | Create a report; search for it; *Mark as recovered*. Optional: portal → Cosmos DB → *Data Explorer* → `lostfound/reports` |
| Upload triggers the function | Upload a photo → AWS console → **Lambda → lostfound-thumbnail-… → Monitor → View CloudWatch logs** (look for `thumbnail created`) → S3 bucket `thumbnails/` folder |
| GA4 custom event | analytics.google.com → **Reports → Realtime**, "Event count by Event name" card shows `upload_photo`, `report_created`… (or *Admin → DebugView*) |
| Terraform | `infra/azure`, `infra/aws`, remote state in the storage account / S3 bucket |
| Pipeline | Create a branch, change something (e.g. a text in `frontend/index.html`), open a PR → the plan comments appear → merge → Deploy runs |
| Secrets in the vault | Portal → **Key Vault → Secrets** (see note below); Function App → *Environment variables* shows only `@Microsoft.KeyVault(...)` references with green ticks; AWS console → **Secrets Manager** |
| Costs | Azure **Cost Management → Cost analysis**; AWS **Billing → Bills** / Cost Explorer |

> To *see* the Key Vault secrets in the portal you need data-plane access yourself:
> ```bash
> az role assignment create --role "Key Vault Secrets User" \
>   --assignee $(az ad signed-in-user show --query id -o tsv) \
>   --scope $(az keyvault show -n kv-lostfound-<suffix> --query id -o tsv)
> ```

---

## Step 11 – Fill in the README blanks

Search `README.md` for `TODO`:

1. **Live app** URL (Step 8).
2. **Demo video** link: YouTube *Unlisted*, OneDrive or Google Drive with "anyone with the link".
3. **Cost screenshots**: save them as `docs/cost-azure.png` and `docs/cost-aws.png`.
4. **Team and contributions** table.

Commit and push. Pushes that only change `.md` files and `docs/` don't trigger a deployment.

---

## Step 12 – Tear down after recording

GitHub → **Actions → Destroy environment → Run workflow** → type `destroy`.
This removes everything Terraform created on both clouds. The bootstrap resources (state storage, OIDC identities, budgets) stay and cost almost nothing. To remove those too, after grading:

```bash
az group delete -n rg-lostfound-tfstate
aws s3 rb s3://lostfound-tfstate-<account-id> --force   # versioned: empty all versions first in the console
aws iam detach-role-policy --role-name lostfound-github-actions --policy-arn arn:aws:iam::aws:policy/PowerUserAccess
aws iam detach-role-policy --role-name lostfound-github-actions --policy-arn arn:aws:iam::aws:policy/IAMFullAccess
aws iam delete-role --role-name lostfound-github-actions
cd infra/entra && terraform destroy
```

You can redeploy any time with **Deploy (main) → Run workflow**.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `RequestDisallowedByPolicy` / region not allowed | Azure for Students limits regions. Portal → *Policy* → *Assignments* shows the allowed list. Set `AZURE_LOCATION` (and `AZURE_SWA_LOCATION`) to an allowed region. |
| Cosmos DB: "free tier already used" | Set `COSMOS_FREE_TIER=false`. |
| Cosmos DB: "high demand in region" | Set `AZURE_COSMOS_LOCATION` to a region that accepts your subscription, e.g. `swedencentral`. The failed attempt leaves an unusable account behind (`provisioningState: Failed`) that is not in the Terraform state: check it with `az cosmosdb show`, then delete that failed account before redeploying. Do not import it. |
| AWS plan fails on a PR before the first deployment | The AWS stack reads the Azure resources, so deploy once (Step 8) before opening PRs. |
| `AADSTS50011` redirect URI mismatch | Do Step 9. The URI must match exactly, including the trailing `/`. |
| `AADSTS65001` / consent required | Accept the consent prompt. If your tenant blocks user consent, an admin must grant consent: *Entra ID → App registrations → Lost & Found Campus → API permissions → Grant admin consent*. |
| API returns 401 | Check that `ENTRA_CLIENT_ID`/`ENTRA_TENANT_ID` match the app registration, then redeploy. |
| API returns 500 right after the first deploy | Key Vault references can take a few minutes. Function App → *Environment variables* should show green ticks; restart the app if needed. |
| Thumbnail stays "Processing photo…" | AWS console → Lambda → *Monitor* → CloudWatch logs. Only JPEG/PNG ≤ 10 MB are processed. |
| CORS error in the browser console | The Static Web App URL is added automatically to the Function CORS and the S3 CORS. For other origins, change `extra_cors_origins`. |
| Key Vault name already exists (after destroy) | Soft-deleted vaults are purged on destroy. If not: `az keyvault purge -n kv-lostfound-<suffix>`. |
| `Error acquiring the state lock` | A previous run was cancelled. Wait, or run `terraform force-unlock <id>` locally. |
