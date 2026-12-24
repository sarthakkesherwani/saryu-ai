# Saryu Kaggle training

Open `saryu_kaggle_lora.ipynb` in Kaggle, enable GPU and Internet, then run the cells in order. The notebook selects a model based on the first GPU's available hardware. A single BF16-capable GPU with at least 68 GiB selects Qwen3.8-27B; smaller GPUs select Qwen3.5-9B or Qwen3-4B-Instruct-2507. The 27B download needs roughly 56 GB of scratch disk space plus headroom.

The notebook includes the same synthetic starter examples as `train.jsonl`. To use your own data, attach a JSONL file to Kaggle and set `DATA_PATH` in the data cell. Each line needs `user` and `assistant` strings. An optional `group` keeps related examples together in the train or validation split.

The run saves a LoRA adapter and tokenizer under `/kaggle/working/saryu-lora/adapter`. Save a Kaggle version to retain output files. The notebook trains text conversations only. The sample data is a starting point and needs review and expansion for production.

The adapter is tied to the selected Qwen base model. It cannot be applied directly to the existing Saryu 2B GGUF. Deployment requires the matching base and a separate integration and evaluation step.
