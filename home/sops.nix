{ config, username, ... }:
{
  sops = {
    age = {
      keyFile = "${config.xdg.configHome}/sops/age/keys-pq.txt";
      sshKeyPaths = [ ];
    };
    defaultSopsFile = ../secrets/secrets.yaml;
    defaultSymlinkPath = "/run/user/1000/secrets";
    secrets = {
      authinfo = {
        format = "binary";
        sopsFile = ../secrets/authinfo;
        path = "/home/${username}/.authinfo";
      };
      "environmentVariables/OPENAI_API_KEY" = { };
      "environmentVariables/OPENROUTER_API_KEY" = { };
      "environmentVariables/DEEPSEEK_API_KEY" = { };
      "environmentVariables/ANTHROPIC_API_KEY" = { };
      "environmentVariables/ANTHROPIC_API_KEY_9E" = { };
      "environmentVariables/GOOGLE_API_KEY" = { };
      "environmentVariables/OPENCODE_SERVER_PASSWORD" = { };
      "environmentVariables/OLLAMA_API_KEY" = { };
      "environmentVariables/GANDI_API_KEY" = { };
    };
  };
}
