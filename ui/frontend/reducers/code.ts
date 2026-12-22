import { PayloadAction, createSlice } from '@reduxjs/toolkit';

import { performFormat } from './output/format';
import { performGistLoad } from './output/gist';

export const HELLO_WORLD: string = `// \`I<%J>\` is a higher-kinded parameter: a type that takes a type.
trait Functor<T, I<%J>> {
    fn fmap<U>(self, f: impl Fn(T) -> U) -> I<U>;
}

impl<T> Functor<T, Option<%J>> for Option<T> {
    fn fmap<U>(self, f: impl Fn(T) -> U) -> Option<U> {
        self.map(f)
    }
}

impl<T> Functor<T, Vec<%J>> for Vec<T> {
    fn fmap<U>(self, f: impl Fn(T) -> U) -> Vec<U> {
        self.into_iter().map(f).collect()
    }
}

fn main() {
    println!("{:?}", Some(20).fmap(|x| x + 1));
    println!("{:?}", vec![1, 2, 3].fmap(|x| x as f64 / 2.0));
}`;

const EMPTY_MAIN = `fn main() {
    println!("Hello, world!");
}`;

export const doAddCrateType = (code: string, crate_type: string): string =>
  `#![crate_type = "${crate_type}"]\n${code}`;

const slice = createSlice({
  name: 'code',
  initialState: HELLO_WORLD,
  reducers: {
    editSingleCode: (_state, action: PayloadAction<string>) => action.payload,

    addMainFunction: (state) => `${state}\n\n${EMPTY_MAIN}`,

    addImport: (state, action: PayloadAction<string>) => action.payload + state,

    addCrateType: (state, action: PayloadAction<string>) => doAddCrateType(state, action.payload),

    enableFeatureGate: (state, action: PayloadAction<string>) =>
      `#![feature(${action.payload})]\n${state}`,
  },
  extraReducers: (builder) => {
    builder
      .addCase(performGistLoad.pending, () => '')
      .addCase(performGistLoad.fulfilled, (state, action) => {
        if (typeof action.payload.code === 'string') {
          return action.payload.code;
        } else {
          return state;
        }
      })
      .addCase(performFormat.fulfilled, (state, action) => {
        if (typeof action.payload.code === 'string') {
          return action.payload.code;
        } else {
          return state;
        }
      });
  },
});

export const { editSingleCode, addMainFunction, addImport, addCrateType, enableFeatureGate } =
  slice.actions;

export default slice.reducer;
