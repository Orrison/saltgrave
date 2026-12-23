"""Draws Saltgrave's source pictures with open image models from Hugging Face.

Every picture is described in assets.json by a prompt and a seed. This script runs the model
and saves each result to tools/art/raw/, which is kept in Git so process.py can rebuild the
game's art without running a model:

    uv run --with torch --with diffusers --with transformers --with accelerate tools/art/generate.py
    uv run ... tools/art/generate.py tank core          # only these pictures
    uv run ... tools/art/generate.py tank --try 1 2 3   # draft seeds into raw/try/ to choose from

The model is Stable Diffusion XL 1.0 with ByteDance's four-step SDXL-Lightning denoiser, both
under the CreativeML Open RAIL++-M license, which places no claim on the pictures they make,
and the MIT-licensed TAESDXL decoder.
It runs on an NVIDIA GPU when there is one and otherwise on the CPU, about 25 seconds a picture
on a recent Mac. (Pass --device mps for a real Mac's GPU; a virtual Mac's GPU computes it wrong.)
"""

import argparse
import json
from pathlib import Path

import torch
from diffusers import AutoencoderTiny, EulerDiscreteScheduler, StableDiffusionXLPipeline, UNet2DConditionModel
from huggingface_hub import hf_hub_download
from safetensors.torch import load_file

BASE = "stabilityai/stable-diffusion-xl-base-1.0"
LIGHTNING = ("ByteDance/SDXL-Lightning", "sdxl_lightning_4step_unet.safetensors")
HERE = Path(__file__).parent


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("names", nargs="*", help="pictures to draw; all of them when left out")
    parser.add_argument("--try", dest="seeds", nargs="+", type=int, help="draft these seeds instead")
    parser.add_argument("--device", default="cuda" if torch.cuda.is_available() else "cpu")
    args = parser.parse_args()

    assets = json.loads((HERE / "assets.json").read_text())
    names = args.names or list(assets)
    unet = UNet2DConditionModel.from_config(BASE, subfolder="unet")
    unet.load_state_dict(load_file(hf_hub_download(*LIGHTNING)))
    # The tiny decoder (MIT license) is many times faster on a CPU and loses nothing the game's
    # 64 and 128 pixel pictures would show.
    vae = AutoencoderTiny.from_pretrained("madebyollin/taesdxl")
    pipe = StableDiffusionXLPipeline.from_pretrained(BASE, unet=unet, vae=vae, torch_dtype=torch.float32)
    pipe.scheduler = EulerDiscreteScheduler.from_config(pipe.scheduler.config, timestep_spacing="trailing")
    pipe.to(args.device)
    for name in names:
        spec = assets[name]
        seeds = args.seeds or [spec["seed"]]
        out_dir = HERE / "raw" / ("try" if args.seeds else "")
        out_dir.mkdir(parents=True, exist_ok=True)
        for seed in seeds:
            image = pipe(
                spec["prompt"],
                num_inference_steps=4,
                guidance_scale=0,
                generator=torch.Generator("cpu").manual_seed(seed),
            ).images[0]
            path = out_dir / (f"{name}-{seed}.webp" if args.seeds else f"{name}.webp")
            image.save(path, quality=92)
            print(path, flush=True)


if __name__ == "__main__":
    main()
