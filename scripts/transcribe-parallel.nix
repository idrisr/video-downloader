{ writeShellApplication, bash, coreutils, findutils, mdformat, fabric-ai }:
writeShellApplication {
  name = "transcribe-parallel";
  runtimeInputs = [ bash coreutils findutils mdformat fabric-ai ];
  text = builtins.readFile ./transcribe_parallel.sh;
}
