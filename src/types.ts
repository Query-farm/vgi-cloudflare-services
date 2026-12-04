/** Stable constructors for SDK 0.52.1's source/declaration export mismatch.
 * Bun loads SDK source where these three exports are instances; its published
 * declarations describe factories. Construct the public Arrow types directly.
 */
import { Bool, Float32, Int32 } from "@query-farm/apache-arrow";

export const bool = () => new Bool();
export const int32 = () => new Int32();
export const float32 = () => new Float32();
