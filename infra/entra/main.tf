data "azuread_client_config" "current" {}

resource "random_uuid" "scope_id" {}

# One app registration is used both by the SPA (sign-in) and as the API audience.
resource "azuread_application" "lostfound" {
  display_name     = var.app_display_name
  sign_in_audience = var.sign_in_audience
  owners           = [data.azuread_client_config.current.object_id]

  api {
    requested_access_token_version = 2

    oauth2_permission_scope {
      id                         = random_uuid.scope_id.result
      value                      = "access_as_user"
      type                       = "User"
      enabled                    = true
      admin_consent_display_name = "Access Lost & Found API"
      admin_consent_description  = "Allows the app to call the Lost & Found API on behalf of the signed-in user."
      user_consent_display_name  = "Access Lost & Found"
      user_consent_description   = "Allows Lost & Found to read and create reports on your behalf."
    }
  }

  single_page_application {
    redirect_uris = var.spa_redirect_uris
  }

  # Microsoft Graph: openid, profile, email, User.Read (delegated)
  required_resource_access {
    resource_app_id = "00000003-0000-0000-c000-000000000000"

    resource_access {
      id   = "e1fe6dd8-ba31-4d61-89e7-88639da4683d" # User.Read
      type = "Scope"
    }
    resource_access {
      id   = "37f7f235-527c-4136-accd-4a02d197296e" # openid
      type = "Scope"
    }
    resource_access {
      id   = "14dad69e-099b-42c9-810b-d002981feec1" # profile
      type = "Scope"
    }
    resource_access {
      id   = "64a6cdd6-aab1-4aaf-94b8-3cc8405e90d0" # email
      type = "Scope"
    }
  }

  optional_claims {
    access_token {
      name = "email"
    }
  }

  # Managed by azuread_application_identifier_uri below. Without this, any later change
  # to the app (e.g. adding a redirect URI) would remove api://<client-id> and break sign-in.
  lifecycle {
    ignore_changes = [identifier_uris]
  }
}

# Application ID URI api://<client-id> (separate resource to avoid a self reference)
resource "azuread_application_identifier_uri" "api" {
  application_id = azuread_application.lostfound.id
  identifier_uri = "api://${azuread_application.lostfound.client_id}"
}

resource "azuread_service_principal" "lostfound" {
  client_id = azuread_application.lostfound.client_id
  owners    = [data.azuread_client_config.current.object_id]
}
