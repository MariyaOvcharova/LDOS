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
  default     = "D:/sis5-vms/base/ubuntu-26.04-final.vdi"
}

variable "vm_folder" {
  description = "Folder where VirtualBox stores the new VMs (disk D: has free space)"
  type        = string
  default     = "D:/sis5-vms"
}

variable "internal_network" {
  description = "Name of the VirtualBox internal network between the VMs (no laptop, no Wi-Fi involved)"
  type        = string
  default     = "sis-net"
}

variable "internal_subnet" {
  description = "Private subnet of the internal network; every VM gets a fixed IP from it (vms.ip)"
  type        = string
  default     = "10.10.10.0/24"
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
  description = "All VMs of the project: resources, network cards and fixed internal IP"
  type = map(object({
    role     = string # ansible group: frontend / backend
    cpus     = number
    memory   = number # MB
    disk     = number # MB
    ip       = string # fixed IP in the internal network (internal_subnet)
    mac      = string # NIC 1 internal network
    mac_nat  = string # NIC 2 NAT: internet for the VM in any network
    app_port = number # laptop port forwarded through NAT to the web site (port 80) in the VM
    ssh_port = number # laptop port forwarded through NAT to SSH (port 22) in the VM
  }))

  validation {
    condition     = length([for k, v in var.vms : k if v.role == "frontend"]) == 1
    error_message = "Exactly one VM must have role = \"frontend\" (it is the Ansible control node)."
  }
}
