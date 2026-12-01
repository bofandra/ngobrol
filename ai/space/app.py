import os

os.environ["GRADIO_ANALYTICS_ENABLED"] = "False"

import gradio as gr
import spaces
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

from proposal import MODEL, MODEL_REVISION, PROMPT, PROMPT_VERSION, Discussion, Draft


tokenizer = AutoTokenizer.from_pretrained(MODEL, revision=MODEL_REVISION, token=False)
model = AutoModelForCausalLM.from_pretrained(
    MODEL, revision=MODEL_REVISION, dtype=torch.bfloat16, token=False
).to("cuda").eval()


@spaces.GPU(duration=45)
@torch.inference_mode()
def generate(discussion_json):
    inputs = tokenizer.apply_chat_template(
        [
            {"role": "system", "content": PROMPT},
            {"role": "user", "content": discussion_json},
        ],
        add_generation_prompt=True,
        tokenize=True,
        return_dict=True,
        return_tensors="pt",
    ).to("cuda")
    output = model.generate(
        **inputs, max_new_tokens=750, do_sample=False, temperature=None, top_p=None, top_k=None
    )
    text = tokenizer.decode(output[0, inputs["input_ids"].shape[1]:], skip_special_tokens=True)
    return text.strip().removeprefix("```json").removesuffix("```").strip()


def draft(payload):
    if not isinstance(payload, str) or len(payload) > 12000:
        raise gr.Error("Expected a bounded discussion JSON payload.")
    try:
        discussion = Discussion.model_validate_json(payload)
    except ValueError:
        raise gr.Error("Expected a topic and 1–6 posts with distinct IDs.") from None

    output = generate(discussion.model_dump_json())
    try:
        result = Draft.model_validate_json(output).check_references(discussion)
    except ValueError:
        raise gr.Error("The model did not return a valid draft. Try a shorter discussion.") from None

    return {
        "model": MODEL,
        "model_revision": MODEL_REVISION,
        "prompt_version": PROMPT_VERSION,
        "draft": result.model_dump(),
    }


if __name__ == "__main__":
    demo = gr.Interface(
        fn=draft,
        inputs=gr.Textbox(label="Synthetic discussion JSON", lines=8),
        outputs=gr.JSON(label="Draft for human review"),
        title="Ngobrol AI",
        description="Test draft factors, causal hypotheses and questions with synthetic posts.",
        api_name="draft",
        flagging_mode="never",
        analytics_enabled=False,
    )
    demo.queue(max_size=8).launch()
