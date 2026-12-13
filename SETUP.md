# Setup guide – accounts, IDs and the first deployment

This guide explains how the project was set up and how to repeat it in new accounts. You will **not** create a single API key or password that goes into GitHub: GitHub logs in to Azure and AWS with **OIDC**. The values you collect are IDs and names, stored as GitHub **variables**.

Time needed: about 1–1.5 hours the first time.

### Status of the current deployment (13 December 2026)

| Item | Status |
|---|---|
| Azure and AWS bootstrap, budgets, GitHub variables (Steps 4, 5 and 7) | ✅ Done |
| Entra ID app registration, including the redirect URI of the live site (Steps 6 and 9) | ✅ Done |
| GA4 property and Web Data Stream (Step 1d) | ✅ Done |
| Deployment to <https://kind-field-0e4aa820f.6.azurestaticapps.net/> (Step 8) | ✅ Done |
| Demo video and cost screenshots in [README.md](README.md) (the AWS screenshot covers 6 to 12 December 2026, just before the deployment) | ✅ Done |

The environment stays online for grading. Step 12 describes how to remove it afterwards.

**Regions:** North Europe (`northeurope`) for the general Azure resources, Sweden Central (`swedencentral`) for Cosmos DB, East US 2 (`eastus2`) for Static Web Apps and Europe (Stockholm) (`eu-north-1`) for AWS.

### Values you supply yourself

This guide is reusable, so its commands and the `*.example` files contain sample values. They are **not** unfinished parts of this project. Replace them with your own values when you deploy your own copy:

| In this guide and the example files | What to enter | Value in the current deployment |
|---|---|---|
| `<suffix>`, `jd7421`, `abc123` | Your name suffix (Step 2) | `fyv612` |
| `G-XXXXXXXXXX` | Your GA4 Measurement ID (Step 1d) | `G-T2P16LTW15` |
| `<owner>/<repo>`, `jane-doe/lost-and-found` | Your GitHub repository | `h-furkanyavuz/lost-and-found` |
| `stlftfstateXXXXX` | Azure state storage account (printed in Step 4) | `stlftfstatefyv612` |
| `<account-id>`, `123456789012`, `XXXXXXXXXXXX` | Your 12-digit AWS account ID | Not published here |
| `00000000-0000-0000-0000-000000000000`, `<client id>`, `<tenant id>` | Your Entra client and tenant IDs (Step 6) | Stored as GitHub variables |

Other text in angle brackets, such as `<your e-mail>`, describes what to enter. Do not reuse this project's suffix or Measurement ID: most resource names must be globally unique, and your visits would be counted in this project's analytics.

---

## Step 0 – Install the tools (Windows)

Open **PowerShell** and run:

```powershell
winget install --id Git.Git -e                 # includes Git Bash
winget install --id OpenJS.NodeJS.LTS -e       # Node 22 or newer
winget install --id Hashicorp.Terraform -e     # 1.10 or newer (the pipeline uses 1.13.4)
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
3. Optional but recommended: *Settings → Code security* → enable **Secret scanning** and **Push protection** (free for public repositories; private ones may need a paid plan).
4. Your repository name in `owner/repo` form (e.g. `jane-doe/lost-and-found`) is your **`GITHUB_REPO`**.

### 1b. Microsoft Azure
1. Go to <https://azure.microsoft.com/free/students> and sign up with your **university e-mail**. You get **USD 100 credit** without a credit card. If you are not eligible, use the normal free account at <https://azure.microsoft.com/free>. The current deployment uses the normal free account. Its credit expires after 30 days, and you must then upgrade to pay-as-you-go to keep the app running.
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
> **Already done for the current deployment.** The Web Data Stream exists, its measurement ID is stored in the GitHub variable `GA_MEASUREMENT_ID`, and the live site uses it. Follow these steps only for a new environment.

1. Go to <https://analytics.google.com> → *Start measuring*.
2. Create an account and a property, e.g. `Lost and Found` and `Lost and Found web`. Pick your time zone and currency.
3. Choose platform **Web** to create a **Web Data Stream**. Enter the site's URL. If you don't know it yet, enter any valid URL and correct it in Step 9. Stream name: e.g. `web`.
4. Copy the **Measurement ID** (format `G-XXXXXXXXXX`). This is **`GA_MEASUREMENT_ID`**. It is not a secret.
5. Optional: *Admin → Events* → after the first upload, mark `upload_photo` as a **key event**.

---

## Step 2 – Choose your suffix → **`NAME_SUFFIX`**

Azure and AWS need globally unique names. Choose **3–8 lowercase letters or digits**, for example your initials plus a number: `jd7421`. All resources get names like `func-lostfound-jd7421` and `lostfound-media-jd7421`.

---

## Step 3 – Put the code on GitHub

From the project folder in Git Bash:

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
cd "<path to the project folder>"
gh auth login        # optional: lets the script set the GitHub variables for you

GITHUB_REPO=<owner>/<repo> NAME_SUFFIX=<suffix> BUDGET_EMAIL=<your e-mail> \
  ./scripts/bootstrap-azure.sh
```

The script creates the **USD 5 budget alert** (an e-mail alert, **not** a spending cap), the Terraform state storage account, the managed identity `id-lostfound-github` with federated credentials for `main` and pull requests, and its roles. At the end it prints:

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

This budget is also an alert, **not** a spending cap. AWS may ask you to verify the e-mail address for budget alerts. Sign in to the AWS account and open the link in the e-mail soon, because it expires after 12 hours. Unverified addresses receive no alerts.

### Add GitHub's ID-based OIDC subjects

GitHub can identify a repository in its OIDC tokens by name (`repo:<owner>/<repo>:…`) or by name plus permanent ID (`repo:<owner>@<owner-id>/<repo>@<repo-id>:…`). The bootstrap scripts register only the first form. For the current deployment, the second form was added by hand on both clouds, so logins work with either one.

1. Get the ID-based name of your repository:
   ```bash
   gh api repos/<owner>/<repo> --jq '"\(.owner.login)@\(.owner.id)/\(.name)@\(.id)"'
   ```
2. **Azure:** add two federated credentials to the managed identity:
   ```bash
   export MSYS_NO_PATHCONV=1      # Git Bash only: do not rewrite the arguments
   REPO_ID="<owner>@<owner-id>/<repo>@<repo-id>"
   az identity federated-credential create --name gh-main-immutable \
     --identity-name id-lostfound-github -g rg-lostfound-tfstate \
     --issuer "https://token.actions.githubusercontent.com" \
     --subject "repo:${REPO_ID}:ref:refs/heads/main" --audiences "api://AzureADTokenExchange"
   az identity federated-credential create --name gh-pr-immutable \
     --identity-name id-lostfound-github -g rg-lostfound-tfstate \
     --issuer "https://token.actions.githubusercontent.com" \
     --subject "repo:${REPO_ID}:pull_request" --audiences "api://AzureADTokenExchange"
   ```
3. **AWS:** IAM → Roles → `lostfound-github-actions` → *Trust relationships* → *Edit trust policy*. Add the same two subjects to the `token.actions.githubusercontent.com:sub` list and keep the existing entries. Running `bootstrap-aws.sh` again does not overwrite this policy.

---

## Step 6 – Create the Entra ID app registration → **`ENTRA_CLIENT_ID`**, **`ENTRA_TENANT_ID`**

> **Already done for the current deployment**, including the redirect URI of the live site (Step 9).

This is Terraform with remote state, applied from your computer with your own `az login`:

```bash
cd infra/entra
cp terraform.tfvars.example terraform.tfvars      # keep only http://localhost:5173/ for now
terraform init -backend-config=../backend-azure.hcl -backend-config="key=entra.tfstate"
terraform apply
terraform output
```

Copy `client_id` → **`ENTRA_CLIENT_ID`** and `tenant_id` → **`ENTRA_TENANT_ID`**. The tenant ID is normally the same as `AZURE_TENANT_ID`.

The app is **single-tenant** (`AzureADMyOrg`): only users and guests of this tenant can sign in. Add testers, including the instructor if needed, under *Entra ID → Users → New user*.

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

Optional variables. The defaults match the current deployment, where the three location variables are also set explicitly to the same values:

| Variable | Default | Change it when |
|---|---|---|
| `AZURE_LOCATION` | `northeurope` | Your subscription only allows some regions |
| `AZURE_COSMOS_LOCATION` | `swedencentral` | Cosmos DB reports that the region has no capacity |
| `AZURE_SWA_LOCATION` | `eastus2` | Your subscription does not allow this region. Must be one of westeurope, eastus2, centralus, westus2, eastasia |
| `COSMOS_FREE_TIER` | `true` | Set to `false` if the free tier is already used in your subscription (uses serverless billing, which has no free tier but costs little at this usage) |

With `gh`, you can set any variable like this: `gh variable set GA_MEASUREMENT_ID -b G-XXXXXXXXXX` (use your own Measurement ID)

**No GitHub *secrets* are needed.**

---

## Step 8 – First deployment

GitHub → **Actions → Deploy (main) → Run workflow**. It takes about 10–15 minutes:

1. Tests
2. `terraform apply` Azure (Cosmos DB takes the longest)
3. `terraform apply` AWS (reads Cosmos DB, writes the S3 keys into Key Vault)
4. Deploy API and run `/api/health`
5. Build and upload the front end

The job summary shows the URL. The current deployment is at <https://kind-field-0e4aa820f.6.azurestaticapps.net/>.

---

## Step 9 – Allow sign-in from the deployed site

> **Already done for the current deployment.** The redirect URI below is registered in Entra ID and the GA4 Web Data Stream is configured. Repeat this step only if the Static Web App gets a new URL, for example after a tear-down and redeployment.

Edit `infra/entra/terraform.tfvars`:

```hcl
spa_redirect_uris = [
  "http://localhost:5173/",
  "https://kind-field-0e4aa820f.6.azurestaticapps.net/",   # the live site, with the trailing slash
]
```

Then run `terraform apply` in `infra/entra`. For a new URL, also update the GA4 Web Data Stream (*Admin → Data streams*) and the **Live app** line at the top of `README.md`.

Open the site → **Sign in** → accept the consent prompt → create a report with a photo. A few seconds later the thumbnail appears: the Lambda ran on AWS and updated Cosmos DB on Azure.

---

## Step 10 – Check that everything works

Use this table to check a deployment or to prepare a demonstration.

| Part | Where to look |
|---|---|
| Entra sign-in | The site → *Sign in with Microsoft* |
| Feature using the database | Create a report; search for it; *Mark as recovered*. Optional: portal → Cosmos DB → *Data Explorer* → `lostfound/reports` |
| Upload triggers the function | Upload a photo → AWS console → **Lambda → lostfound-thumbnail-… → Monitor → View CloudWatch logs** (look for `thumbnail created`) → S3 bucket `thumbnails/` folder |
| GA4 custom event | analytics.google.com → **Reports → Realtime**, "Event count by Event name" card shows `upload_photo`, `report_created`… (or *Admin → DebugView*) |
| Terraform | `infra/azure`, `infra/aws`, remote state in the storage account / S3 bucket |
| Pipeline | Create a branch, change something (e.g. a text in `frontend/index.html`), open a PR → the plan comments appear → merge → Deploy runs |
| Secrets in the vault | Portal → **Key Vault → Secrets** (see note below); Function App → *Environment variables* shows the secret settings as `@Microsoft.KeyVault(...)` references with green ticks; AWS console → **Secrets Manager** |
| Costs | Azure **Cost Management → Cost analysis**; AWS **Billing → Bills** / Cost Explorer |

> To *see* the Key Vault secrets in the portal you need data-plane access yourself:
> ```bash
> export MSYS_NO_PATHCONV=1      # Git Bash only: do not rewrite the scope path
> az role assignment create --role "Key Vault Secrets User" \
>   --assignee "$(az ad signed-in-user show --query id -o tsv | tr -d '\r')" \
>   --scope "$(az keyvault show -n kv-lostfound-<suffix> --query id -o tsv | tr -d '\r')"
> ```
> Never show secret values in a recording or screenshot.

---

## Step 11 – Update the documentation for a new environment

> **Already done for the current deployment.**

In `README.md`, update:

1. The **Live app** URL and the **Project Demonstration** link.
2. The [deployed resource names](README.md#deployed-resource-names), the regions and the Measurement ID.
3. The cost screenshots `docs/cost-azure.png` and `docs/cost-aws.png`, and the text next to them. In AWS Cost Explorer, set the date range to include the current month, because the default range can leave it out. Hide account IDs and e-mail addresses.

Commit and push. Pushes to `main` that only change `.md` files and `docs/` don't trigger a deployment.

---

## Step 12 – Tear down after grading

> This takes the live site offline. Wait until the grader no longer needs the URL.

GitHub → **Actions → Destroy environment → Run workflow** → type `destroy`.
This removes everything the `infra/aws` and `infra/azure` stacks created. The Entra ID app registration and the bootstrap resources (state storage, OIDC identities, budgets) stay and cost almost nothing. To remove those too, run these commands from the project folder. Destroy `infra/entra` first, because its state is in the storage account that the next command deletes:

```bash
(cd infra/entra && terraform destroy)
az group delete -n rg-lostfound-tfstate
aws s3 rb s3://lostfound-tfstate-<account-id> --force   # versioned: empty all versions first in the console
aws iam detach-role-policy --role-name lostfound-github-actions --policy-arn arn:aws:iam::aws:policy/PowerUserAccess
aws iam detach-role-policy --role-name lostfound-github-actions --policy-arn arn:aws:iam::aws:policy/IAMFullAccess
aws iam delete-role --role-name lostfound-github-actions
# only if no other project in the account uses GitHub OIDC:
aws iam delete-open-id-connect-provider --open-id-connect-provider-arn arn:aws:iam::<account-id>:oidc-provider/token.actions.githubusercontent.com
```

Delete the two budgets in the Azure and AWS consoles, and the GA4 property in Google Analytics, if you no longer need them.

As long as the bootstrap resources and the app registration still exist, you can redeploy with **Deploy (main) → Run workflow**. The new Static Web App gets a different URL, so repeat Step 9.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `RequestDisallowedByPolicy` / region not allowed | Azure for Students limits regions. Portal → *Policy* → *Assignments* shows the allowed list. Set `AZURE_LOCATION` (and `AZURE_SWA_LOCATION`) to an allowed region. |
| Cosmos DB: "free tier already used" | Set `COSMOS_FREE_TIER=false`. |
| Cosmos DB: "high demand in region" | Set `AZURE_COSMOS_LOCATION` to a region that accepts your subscription, e.g. `swedencentral`. The failed attempt can leave an unusable account behind (`provisioningState: Failed`) that is not in the Terraform state, and the next run then stops with "already exists … needs to be imported". This happened during the first deployment of this project. Check the account with `az cosmosdb show`, then delete that failed account before redeploying. Do not import it. |
| AWS plan fails on a PR before the first deployment | The AWS stack reads the Azure resources, so deploy once (Step 8) before opening PRs. |
| `AADSTS50011` redirect URI mismatch | Do Step 9. The URI must match exactly, including the trailing `/`. |
| `AADSTS50020` / account does not exist in the tenant | The app is single-tenant. Add the account as a user or guest in the tenant (Step 6). |
| GitHub Actions cannot log in to Azure or AWS (no matching federated identity / not authorized to assume the role) | The OIDC subject is not registered. Compare the subject in the error or log with the federated credentials and the IAM trust policy (Step 5). |
| `terraform plan` (Azure) always shows "0 to add, 2 to change, 0 to destroy" | Expected: nothing is added or destroyed. Function App: the provider does not read back the empty `AzureWebJobsStorage` setting (see `infra/azure/function.tf`). Static Web App: the deployment records the repository URL and branch on the app, and Terraform does not manage them. |
| `AADSTS65001` / consent required | Accept the consent prompt. If your tenant blocks user consent, an admin must grant consent: *Entra ID → App registrations → Lost & Found Campus → API permissions → Grant admin consent*. |
| API returns 401 | Check that `ENTRA_CLIENT_ID`/`ENTRA_TENANT_ID` match the app registration, then redeploy. |
| API returns 500 right after the first deploy | Key Vault references can take a few minutes. Function App → *Environment variables* should show green ticks; restart the app if needed. |
| Thumbnail stays "Processing photo…" | AWS console → Lambda → *Monitor* → CloudWatch logs. Only JPEG/PNG ≤ 10 MB are processed. |
| CORS error in the browser console | The Static Web App URL is added automatically to the Function CORS and the S3 CORS. For other origins, change `extra_cors_origins`. |
| Key Vault name already exists (after destroy) | Soft-deleted vaults are purged on destroy. If not: `az keyvault purge -n kv-lostfound-<suffix>`. |
| `Error acquiring the state lock` | A previous run was cancelled. Wait, or run `terraform force-unlock <id>` locally. |
