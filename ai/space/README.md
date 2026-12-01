---
title: Ngobrol AI
sdk: gradio
sdk_version: 6.12.0
python_version: 3.12.12
app_file: app.py
---

# Ngobrol AI development Space

The private Space accepts synthetic discussions and returns draft factors, signed causal hypotheses and follow-up questions. It has no database connection. The Flutter demo continues to use its simulated facilitator.

## Test the endpoint

Use Hugging Face's Gradio client with a token that can read the private Space. Store the token in the server's secret store for integration.

```python
import json
import os

from gradio_client import Client

client = Client("Bofandra/ngobrol-ai", token=os.environ["HF_TOKEN"])
discussion = {
    "topic": "Kemacetan dekat sekolah",
    "posts": [
        {"id": "p1", "body": "Saat lebih banyak mobil berhenti di depan sekolah, antrean makin panjang."},
        {"id": "p2", "body": "Orang tua mungkin kesulitan mencari tempat menurunkan anak."},
    ],
}
draft = client.predict(json.dumps(discussion), api_name="/draft")
```

The endpoint checks the output schema, source post IDs, unique factor labels, link endpoints and polarity. Each result includes the model revision and prompt version. Source IDs track where a hypothesis came from. A human reviewer still needs to check whether the source supports it.

Before sending player data, implement authorized context selection and the review queue in Supabase. Call the Space from the server and retain draft provenance when reviewing or accepting proposals. Free ZeroGPU capacity has a queue and a daily quota.
