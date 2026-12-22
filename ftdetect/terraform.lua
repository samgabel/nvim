vim.filetype.add({
    extension = {
        tofu = "terraform",
        tfstate = "json",
        tfbackend = "hcl",
    },
    filename = {
        [".terraformrc"] = "hcl",
    },
    pattern = {
        [".*%.tfstate%.backup"] = "json",
        [".*%.tftest%.hcl"] = "terraform",
        [".*%.tofutest%.hcl"] = "terraform",
    },
})
