#!/usr/bin/env python3
"""Train the float CNN and save the best validation checkpoint."""
import argparse, json, random
from pathlib import Path
import numpy as np
import torch
from torch import nn
from torch.utils.data import DataLoader
from afh_cnn.data import FeatureDataset, load_npz, scalar_normalization
from afh_cnn.model import SpectrumCNN

ROOT = Path(__file__).resolve().parent

def evaluate(model, loader, device):
    criterion = nn.CrossEntropyLoss()
    total_loss = 0.0; correct = 0; count = 0
    model.eval()
    with torch.no_grad():
        for features, labels in loader:
            features, labels = features.to(device), labels.to(device)
            logits = model(features)
            total_loss += float(criterion(logits, labels)) * labels.shape[0]
            correct += int((logits.argmax(1) == labels).sum())
            count += labels.shape[0]
    return total_loss / count, correct / count

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", type=Path, default=ROOT / "training_config.json")
    parser.add_argument("--train", type=Path, default=ROOT / "data/afh5/train.npz")
    parser.add_argument("--val", type=Path, default=ROOT / "data/afh5/val.npz")
    parser.add_argument("--output", type=Path, default=ROOT / "artifacts/afh5_float.pt")
    parser.add_argument("--epochs", type=int, default=None)
    args = parser.parse_args()
    config = json.loads(args.config.read_text())
    epochs = args.epochs or int(config["epochs"])
    seed = int(config["seed"])
    random.seed(seed); np.random.seed(seed); torch.manual_seed(seed)

    length = int(config["input_length"])
    train_x, train_y = load_npz(args.train, length)
    val_x, val_y = load_npz(args.val, length)
    classes = int(config["num_classes"])
    if min(train_y.min(), val_y.min()) < 0 or max(train_y.max(), val_y.max()) >= classes:
        raise ValueError("dataset labels are outside the configured class range")
    mean, std = scalar_normalization(train_x)
    train_set = FeatureDataset(train_x, train_y, mean, std)
    val_set = FeatureDataset(val_x, val_y, mean, std)
    generator = torch.Generator().manual_seed(seed)
    train_loader = DataLoader(train_set, batch_size=int(config["batch_size"]), shuffle=True, generator=generator)
    val_loader = DataLoader(val_set, batch_size=int(config["batch_size"]), shuffle=False)

    model_args = {key: int(config[key]) for key in
                  ("input_length", "num_classes", "channels_1", "channels_2", "kernel_size")}
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    model = SpectrumCNN(**model_args).to(device)
    optimizer = torch.optim.Adam(model.parameters(), lr=float(config["learning_rate"]))
    criterion = nn.CrossEntropyLoss(); best_accuracy = -1.0
    args.output.parent.mkdir(parents=True, exist_ok=True)
    for epoch in range(1, epochs + 1):
        model.train()
        for features, labels in train_loader:
            features, labels = features.to(device), labels.to(device)
            optimizer.zero_grad(set_to_none=True)
            loss = criterion(model(features), labels)
            loss.backward(); optimizer.step()
        val_loss, val_accuracy = evaluate(model, val_loader, device)
        print(f"epoch={epoch:03d} val_loss={val_loss:.6f} val_accuracy={val_accuracy:.4f}")
        if val_accuracy > best_accuracy:
            best_accuracy = val_accuracy
            torch.save({"model_state": model.state_dict(), "model_args": model_args,
                        "normalization": {"mean": mean, "std": std}, "seed": seed,
                        "best_val_accuracy": best_accuracy}, args.output)
    print(f"saved={args.output} best_val_accuracy={best_accuracy:.4f} device={device}")

if __name__ == "__main__":
    main()
