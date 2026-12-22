variable "vboxmanage" {
  description = "Full path to VBoxManage.exe"
  type        = string
  default     = "C:/Program Files/Oracle/VirtualBox/VBoxManage.exe"
}

variable "iso_path" {
  description = "Ubuntu Server ISO used for the unattended install"
  type        = string
}

variable "install_mode" {
  description = "iso = unattended Ubuntu install from the ISO (~20-30 min); image = clone the prepared base image (~3-5 min)"
  type        = string
  default     = "iso"
  validation {
    condition     = contains(["iso", "image"], var.install_mode)
    error_message = "install_mode must be \"iso\" or \"image\"."
  }
}

variable "run_ansible" {
  description = "Run the Ansible playbook after the VMs are ready (false = only create clean VMs, e.g. to make the base image)"
  type        = bool
  default     = true
}

variable "base_image" {
  description = "Base Ubuntu disk for install_mode = image (made by scripts/make-base-image.ps1)"
  type        = string
  default     = "D:/sis5-vms/base/ubuntu-26.04-base.vdi"
}

variable "vm_folder" {
  description = "Folder where VirtualBox stores the new VMs (disk D: has free space)"
  type        = string
  default     = "D:/sis5-vms"
}

variable "bridge_adapter" {
  description = "Host network card for the bridged adapter. Empty = found automatically (the card with internet now)"
  type        = string
  default     = ""
}

variable "vm_user" {
  description = "Linux user created on every VM"
  type        = string
  default     = "mariya"
}

variable "vm_password" {
  description = "Password of the Linux user (only in terraform.tfvars, not in git)"
  type        = string
  sensitive   = true
}

variable "vms" {
  description = "All VMs of the project: resources and network card MAC (IP comes from DHCP)"
  type = map(object({
    role     = string # ansible group: frontend / backend
    cpus     = number
    memory   = number # MB
    disk     = number # MB
    mac      = string # NIC 1 bridged, fixed MAC: OpenTofu finds the VM by it (IPv6 link-local)
    mac_nat  = string # NIC 2 NAT: internet for the VM in any network
    app_port = number # laptop port forwarded through NAT to the app (port 5000) in the VM
    ssh_port = number # laptop port forwarded through NAT to SSH (port 22) in the VM
  }))
}
