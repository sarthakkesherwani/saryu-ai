# Saryu Kaggle training

Open `saryu_kaggle_lora.ipynb` in Kaggle, enable GPU and Internet, then run the cells in order. This version selects Qwen3-14B and trains a 4-bit QLoRA adapter on the first GPU. Kaggle T4 x2 has separate GPU memories. The notebook uses a 512-token training limit to reduce memory demand.

The notebook embeds the same 155 synthetic examples as `train.jsonl`. To use your own data, attach a JSONL file to Kaggle and set `DATA_PATH` in the data cell. Each line needs `user` and `assistant` strings. An optional `group` keeps related examples together in the train or validation split.

The run saves a LoRA adapter and tokenizer under `/kaggle/working/saryu-lora/adapter`. Save a Kaggle version to retain output files. Review answers to new questions before deployment. The example data is a starter and needs expansion and review for production.

The adapter is tied to Qwen3-14B. It cannot be applied directly to the existing Saryu 2B GGUF. Deployment requires the matching base and a separate integration and evaluation step.
