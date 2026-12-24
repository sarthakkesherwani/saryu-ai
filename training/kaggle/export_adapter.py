"""Merge the Saryu QLoRA adapter into its matching Qwen base for GGUF export."""
import argparse
from pathlib import Path
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from peft import PeftModel

BASE = "Qwen/Qwen3-4B-Instruct-2507"

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--adapter", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if not (args.adapter / "adapter_config.json").is_file() or not (args.adapter / "adapter_model.safetensors").is_file():
        parser.error("Adapter config and weights are required")
    if args.output.exists() and any(args.output.iterdir()):
        parser.error("Output directory must be empty")
    model = AutoModelForCausalLM.from_pretrained(BASE, torch_dtype=torch.float16, device_map={"": "cpu"}, low_cpu_mem_usage=True)
    model = PeftModel.from_pretrained(model, str(args.adapter))
    model = model.merge_and_unload()
    model.save_pretrained(args.output, safe_serialization=True, max_shard_size="2GB")
    AutoTokenizer.from_pretrained(BASE).save_pretrained(args.output)
    print("Merged model saved to", args.output)

if __name__ == "__main__":
    main()
