# Saryu Kaggle training

Open `saryu_kaggle_lora.ipynb` in Kaggle, enable GPU and Internet, then run the cells in order. This version selects Qwen3-4B-Instruct-2507 and trains a 4-bit QLoRA adapter on the first GPU. Kaggle T4 x2 has separate GPU memories. The notebook uses a 512-token training limit to reduce memory demand.

The notebook embeds the same 155 synthetic examples as `train.jsonl`. To use your own data, attach a JSONL file to Kaggle and set `DATA_PATH` in the data cell. Each line needs `user` and `assistant` strings. An optional `group` keeps related examples together in the train or validation split.

The run saves a LoRA adapter and tokenizer under `/kaggle/working/saryu-lora/adapter`. Save a Kaggle version to retain output files. Review answers to new questions before deployment. The example data is a starter and needs expansion and review for production.

The adapter is tied to Qwen3-4B-Instruct-2507. It cannot be applied directly to the existing Saryu 2B GGUF. Deployment requires the matching base and a separate integration and evaluation step.

## 8 GB laptop

For an immediate local baseline, use the Q4_K_M version with Ollama. The model download is about 2.5 GB. Start with a 2,048-token context to leave memory for the operating system and other apps. Speed depends on the laptop CPU and GPU.

Install Ollama, then run `ollama create saryu-4b -f Modelfile` from this directory. Run `ollama run saryu-4b` to chat. The Modelfile uses the original quantized base. To deploy a trained adapter, export or merge it with the matching base and convert the resulting model to GGUF using a compatible toolchain. Evaluate it before replacing the app model.
