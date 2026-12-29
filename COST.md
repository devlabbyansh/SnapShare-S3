# SnapShare — Monthly AWS Cost Estimate

**Workload:** 1,000 uploads per day  
**Region assumed:** `us-east-1` (N. Virginia)  
**Billing period:** 30 days (30,000 uploads per month)

This is an estimate, not a guaranteed bill. Actual charges depend on image sizes, how often links are opened, object retention, account-level free allowances, region and current AWS prices. Taxes, support plans and enterprise discounts are excluded.

## 1. Workload assumptions

| Assumption | Value | Notes |
|---|---:|---|
| Upload volume | 1,000/day; 30,000/month | 30-day month |
| Average original image | 1.5 MB | Application limit is 4 MB (`src/handlers/upload.py`) |
| Average thumbnail | 30 KB (0.03 MB) | Assumption for a max 300 × 300 px thumbnail |
| Average stored per upload | 1.53 MB | Original plus thumbnail |
| New data stored each month | 45,900 MB, about 44.82 GiB | 30,000 × 1.53 MB |
| Month 1 average storage | About 22.41 GiB-month | Assumes uploads arrive evenly through the month |
| Month 1 ending storage | About 44.82 GiB | Before deletions |
| Lambda memory | 512 MB | Configured in `template.yaml` |
| Lambda architecture | x86_64 | Configured in `template.yaml` |
| Average Lambda duration | 500 ms | Planning assumption; observed ~511 ms on local emulator |
| API Gateway calls | 60,000/month | 30,000 POST requests plus 30,000 browser OPTIONS preflight requests |
| S3 PUT requests | 60,000/month | Two writes per upload (original + thumbnail) |
| S3 GET requests | 180,000/month | Assumes three views per upload, with each view retrieving both objects |
| Average downloads | 90,000 originals and 90,000 thumbnails | Derived from the viewing assumption |
| CloudWatch log ingestion | About 0.06 GB/month | Assumes about 2 KB of logs per upload (`RetentionInDays: 14` in `template.yaml`) |

The three-views-per-upload assumption is only a traffic model. It is not measured usage. If users open the links more often, GET requests and data transfer will increase.

## 2. Pricing assumptions

The following approximate `us-east-1` list rates are used for modelling. Confirm current rates with the [AWS Pricing Calculator](https://calculator.aws/) before deployment.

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

This total is **approximately $4.36/month only when the assumed 100 GB monthly internet data transfer allowance is available** to this workload. It also uses the listed compute and logging rates rather than subtracting their free allowances.

### Scenarios to keep in mind

| Scenario | Approximate Month 1 cost | Explanation |
|---|---:|---|
| 100 GB transfer allowance available | **~$4.36/month** | Modelled list-price costs with 100 GB of transfer excluded |
| 100 GB allowance already consumed | **~$13.36/month** | Adds about $9.00 for the 100 GB of outbound transfer |
| Eligible compute, API and logging allowances available | Potentially lower | Depends on account eligibility and remaining allowance |

The API Gateway first-year allowance can also reduce the eligible-account scenario. S3 free allowances were omitted from the conservative calculation. Actual free-tier treatment depends on the account and current AWS terms.

**Conclusion:** This workload is **not** a guaranteed $5/month cost. It is approximately **$4.36/month** only when the assumed 100 GB data-transfer allowance is available; if that allowance is already consumed elsewhere in the account, the Month 1 estimate rises to approximately **$13.36/month**.

## 4. Storage growth if objects are never deleted

The estimate above uses average storage during Month 1. At the end of Month 1, about 44.82 GiB has accumulated.

If uploads continue at the same rate and objects are retained indefinitely:

| Point in time | Approximate stored data | Approximate storage charge at $0.023/GB-month |
|---|---:|---:|
| End of Month 1 | 44.82 GiB | $1.03/month |
| End of Month 12 | 537.84 GiB | $12.37/month |

Using the same other Month 1 assumptions, the modelled total at the end of Month 1 is about $4.88/month and at the end of Month 12 about $16.22/month (assuming the 100 GB transfer allowance is available).

Currently `template.yaml` configures only a 7-day `AbortIncompleteMultipartUpload` lifecycle rule and does **not** expire uploaded objects automatically. Adding an object expiration rule would cap storage growth if permanent retention is not needed.

## 5. Main cost drivers and possible improvements

1. **Data transfer is the largest Month 1 cost driver** in this viewing scenario. Serving thumbnails by default (or adding CloudFront) reduces outbound S3 transfer.
2. **Storage grows over time** because objects are not expired by default. A lifecycle policy can expire or tier older uploads.
3. **API Gateway REST API** is used in `template.yaml` for straightforward `BinaryMediaTypes` support with `multipart/form-data`. An HTTP API costs less per million calls, though binary handling must be tested before switching.
4. **Lambda architecture and duration** affect compute cost. Switching from `x86_64` to `arm64` lowers duration pricing after benchmarking real workloads.
5. **SSE-S3 (`AES256`)** is configured in `template.yaml`, avoiding per-request AWS KMS charges associated with SSE-KMS.
6. **Log retention** is set to 14 days in `template.yaml`, and request bodies, credentials, and presigned URLs are not logged.

## 6. Pricing validation checklist

- Re-enter this workload in the [AWS Pricing Calculator](https://calculator.aws/) for `us-east-1` with current live rates.
- Measure real Lambda execution duration and average image size after deploying to AWS.
- Recalculate if download counts, retention policy, or region change.

**Pricing note:** This document uses approximate published rates as modelling inputs. It does not claim that each rate matches a live AWS invoice.
