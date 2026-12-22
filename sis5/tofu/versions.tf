terraform {
  required_version = ">= 1.6.0"

  required_providers {
    # writes generated files (inventory, autoinstall config, SSH key)
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    # generates the SSH key pair for the VMs
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
    # runs my PowerShell scripts that find the laptop network and the VM IPs
    external = {
      source  = "hashicorp/external"
      version = "~> 2.3"
    }
  }
}
