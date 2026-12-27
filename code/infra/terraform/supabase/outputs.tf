locals {
  project_refs = {
    localhost = module.localhost.project_ref
    dev       = module.dev.project_ref
    stg       = module.stg.project_ref
    prod      = module.prod.project_ref
  }
}

output "project_refs" {
  description = "Project ref (ID) của các project Supabase theo môi trường"
  value       = local.project_refs
  sensitive   = true # log công khai, xem bằng terraform output -json project_refs
}

output "api_urls" {
  description = "URL API của các project Supabase theo môi trường"
  value       = { for env, ref in local.project_refs : env => "https://${ref}.supabase.co" }
  sensitive   = true
}

output "anon_keys" {
  description = "Anon key (public) của các project Supabase theo môi trường"
  value = {
    localhost = module.localhost.anon_key
    dev       = module.dev.anon_key
    stg       = module.stg.anon_key
    prod      = module.prod.anon_key
  }
  sensitive = true
}
