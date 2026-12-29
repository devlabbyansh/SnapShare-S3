# SnapShare — Monthly AWS Cost Estimate

**Workload:** 1,000 uploads per day  
**Region assumed:** `us-east-1` (N. Virginia)  
**Billing period:** 30 days (30,000 uploads per month)

This is an estimate, not a guaranteed bill. Actual charges depend on image sizes, how often links are opened, object retention, account-level free allowances, region and current AWS prices. Taxes, support plans and enterprise discounts are excluded.

## 1. Workload assumptions

| Assumption | Value | Notes |
|---|---:|---|
| Upload volume | 1,000/day; 30,000/month | 30-day month |
| Average original image | 1.5 MB | Application limit is intended to be 4 MB; confirm against final code |
| Average thumbnail | 30 KB (0.03 MB) | Assumption for a 300 × 300 px thumbnail |
| Average stored per upload | 1.53 MB | Original plus thumbnail |
| New data stored each month | 45,900 MB, about 44.82 GiB | 30,000 × 1.53 MB |
| Month 1 average storage | About 22.41 GiB-month | Assumes uploads arrive evenly through the month |
| Month 1 ending storage | About 44.82 GiB | Before deletions |
| Lambda memory | 512 MB | Confirm against final SAM template |
| Lambda architecture | x86_64 | Confirm against final SAM template |
| Average Lambda duration | 500 ms | Planning assumption; measure after deployment |
| API Gateway calls | 60,000/month | 30,000 POST requests plus an assumed 30,000 OPTIONS preflight requests |
| S3 PUT requests | 60,000/month | Two writes per upload |
| S3 GET requests | 180,000/month | Assumes three views per upload, with each view retrieving both objects |
| Average downloads | 90,000 originals and 90,000 thumbnails | Derived from the viewing assumption |
| CloudWatch log ingestion | About 0.06 GB/month | Assumes about 2 KB of logs per upload |

The three-views-per-upload assumption is only a traffic model. It is not measured usage. If users open the links more often, GET requests and data transfer will increase.

## 2. Pricing assumptions

The following approximate `us-east-1` list rates are used for modelling. Confirm current rates with the [AWS Pricing Calculator](https://calculator.aws/) before submission or deployment.

| Service | Approximate rate used | Free allowance considered |
|---|---:|---|
| Lambda requests | $0.20 per 1 million requests | 1 million requests/month for eligible accounts |
| Lambda duration (x86_64) | $0.0000166667 per GB-second | 400,000 GB-seconds/month for eligible accounts |
| API Gateway REST API | $3.50 per 1 million calls | First-year allowance may apply to eligible accounts |
| S3 Standard storage | $0.023 per GB-month | S3 free allowance may apply to eligible accounts; omitted from conservative calculation |
| S3 PUT requests | $0.005 per 1,000 requests | S3 free allowance may apply to eligible accounts; omitted from conservative calculation |
| S3 GET requests | $0.0004 per 1,000 requests | S3 free allowance may apply to eligible accounts; omitted from conservative calculation |
| Internet data transfer out | $0.09 per GB for the modelled tier | First 100 GB/month may be free, aggregated across eligible AWS services and subject to AWS terms |
| CloudWatch Logs ingestion | $0.50 per GB | Free allowance may apply to eligible accounts |

Free Tier eligibility and terms can change. Allowances are account-level and may already be used by other workloads. Do not assume this project receives the full allowance.

## 3. Month 1 calculation

### Storage

New data written in Month 1:

`30,000 uploads × 1.53 MB = 45,900 MB ≈ 44.82 GiB`

Assuming uploads arrive evenly through the month, average Month 1 storage is approximately:

`44.82 ÷ 2 = 22.41 GiB-month`

### Data transfer

Under the assumed three views per upload:

- Original downloads: `30,000 × 3 × 1.5 MB = 135,000 MB`
- Thumbnail downloads: `30,000 × 3 × 0.03 MB = 2,700 MB`
- Total: `137,700 MB ≈ 134.47 GiB`

Using the model's 100 GB free-transfer allowance, the chargeable amount is approximately 34.47 GB:

`34.47 × $0.09 ≈ $3.10`

The actual AWS billing conversion and eligible allowance should be checked in the Pricing Calculator. This is an approximation.

### Estimated Month 1 charges

| Line item | Calculation | Approximate list-price cost |
|---|---|---:|
| Lambda requests | 30,000 × $0.20 / 1,000,000 | $0.006 |
| Lambda duration | 30,000 × 0.5 GB × 0.5 s = 7,500 GB-s | $0.125 |
| API Gateway REST API | 60,000 × $3.50 / 1,000,000 | $0.210 |
| S3 Standard storage | 22.41 × $0.023 | $0.515 |
| S3 PUT requests | 60,000 / 1,000 × $0.005 | $0.300 |
| S3 GET requests | 180,000 / 1,000 × $0.0004 | $0.072 |
| Internet data transfer out | (134.47 − 100) × $0.09 | $3.102 |
| CloudWatch Logs ingestion | 0.06 × $0.50 | $0.030 |
| **Estimated total** | | **About $4.36/month** |

This total assumes the first 100 GB of monthly internet data transfer out is available to this workload. It also uses the listed compute and logging rates rather than subtracting their free allowances.

### Scenarios to keep in mind

| Scenario | Approximate Month 1 cost | Explanation |
|---|---:|---|
| 100 GB transfer allowance available | $4.36 | Modelled list-price costs with 100 GB of transfer excluded |
| 100 GB allowance already used elsewhere | $13.36 | Adds about $9.00 for the previously free 100 GB |
| Eligible compute, API and logging allowances available | Potentially lower | Depends on account eligibility and remaining allowance |

The API Gateway first-year allowance can also reduce the eligible-account scenario. The S3 free allowances were omitted from the conservative calculation. Actual free-tier treatment depends on the account and current AWS terms.

**Conclusion:** The model is below $5/month only under the stated traffic and free-transfer assumptions. It is not a guaranteed cost ceiling. If the account's 100 GB transfer allowance has already been consumed, the estimate is materially higher.

## 4. Storage growth if objects are never deleted

The estimate above uses average storage during Month 1. At the end of Month 1, about 44.82 GiB has accumulated.

If uploads continue at the same rate and objects are retained indefinitely:

| Point in time | Approximate stored data | Approximate storage charge at $0.023/GB-month |
|---|---:|---:|
| End of Month 1 | 44.82 GiB | $1.03/month |
| End of Month 12 | 537.84 GiB | $12.37/month |

Using the same other Month 1 assumptions, the modelled total at the end of Month 1 is about $4.88/month and at the end of Month 12 about $16.22/month. These are illustrative run-rate estimates, not a forecast of a fixed bill.

A lifecycle expiration policy can control storage growth if the product does not need to retain uploads permanently. No retention policy should be claimed unless it is actually configured in the infrastructure.

## 5. Main cost drivers and possible improvements

1. **Data transfer is the largest Month 1 cost driver** in this viewing scenario. Serving thumbnails by default can reduce download size substantially.
2. **Storage grows over time** if uploaded objects are kept indefinitely. A lifecycle policy can expire objects after an agreed retention period.
3. **API Gateway REST API** is used in this model because the implementation is planned around REST API binary media type support for multipart uploads. An HTTP API may cost less, but changing API type requires checking binary payload handling and emulator compatibility.
4. **Lambda architecture and duration** affect compute cost. Measure actual execution time before changing architecture or memory settings.
5. **SSE-S3 encryption** avoids per-request AWS KMS charges associated with SSE-KMS. Confirm the final bucket encryption configuration.
6. **Log volume and retention** should be kept sensible. Do not log image bodies, credentials or presigned URLs.

## 6. What must be confirmed before submission

- Confirm the final Lambda memory, architecture and timeout in `template.yaml`.
- Measure average Lambda duration with representative images.
- Confirm whether the frontend causes OPTIONS preflight requests.
- Confirm the actual presigned URL download pattern or clearly retain it as an assumption.
- Confirm the S3 encryption and lifecycle configuration from the deployed template.
- Enter the workload into the [AWS Pricing Calculator](https://calculator.aws/) for `us-east-1`.
- Save the calculator result or record the date and rates used.
- Recalculate if image retention, average file size or download volume changes.

**Pricing note:** This document uses approximate published rates as modelling inputs. It does not claim that each rate was independently checked against a live AWS price page at the time of writing.
