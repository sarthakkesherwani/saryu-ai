# Export the trained Saryu adapter

Download the complete `saryu-lora/adapter` folder from Kaggle version 387586842. The adapter is tied to Qwen3-4B-Instruct-2507.

On a machine with sufficient RAM and disk, install torch, transformers, peft, accelerate and safetensors. Run

```sh
python export_adapter.py --adapter /path/to/adapter --output /path/to/merged
```

Use a recent llama.cpp checkout supporting Qwen3 to convert and quantize the merged model

```sh
python /path/to/llama.cpp/convert_hf_to_gguf.py /path/to/merged --outfile saryu-f16.gguf --outtype f16
/path/to/llama.cpp/build/bin/llama-quantize saryu-f16.gguf Saryu-AI-4B-Q4_K_M.gguf Q4_K_M
```

The resulting GGUF needs to be packaged and loaded by the Saryu app. The current app still references its original 2B model. Update the macOS build model path and Windows model distribution to the exported file, then test chat, coding and study on both platforms. The Modelfile in this directory uses the unmodified base and does not contain the trained adapter.
