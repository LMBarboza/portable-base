{
  programs.git = {
    enable = true;
    settings = {
      user.name = "LMBarboza";
      user.email = "leon.uchoa@gmail.com";
      init.defaultBranch = "main";
      # The portable HOME has no ~/.ssh/config or known_hosts: ignore host ssh
      # config and accept new host keys on first contact. Keys come from the
      # SSH agent (forwarded with ssh -A, or the desktop agent locally).
      core.sshCommand = "ssh -F /dev/null -o StrictHostKeyChecking=accept-new";
    };
  };
}
