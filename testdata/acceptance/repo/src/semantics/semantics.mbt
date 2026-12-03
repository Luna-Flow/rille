pub fn stable_condition(alpha_flag : Bool, beta_flag : Bool) -> Int {
  if alpha_flag && beta_flag {
    return 1
  }
  if alpha_flag && beta_flag {
    return 2
  }
  0
}

pub fn changed_state(value : Int, threshold : Int) -> Int {
  let mut current = value
  if current > threshold {
    current = current + 1
  }
  if current > threshold {
    return 1
  }
  0
}

pub fn shadowed(flag : Bool) -> Int {
  let flag = false
  if flag {
    1
  } else {
    2
  }
}

pub fn branch_join(flag : Bool) -> Int {
  let mut value = 0
  if flag {
    value = 1
  } else {
    value = 2
  }
  value
}

pub fn external_effect(value : Int) -> Int {
  touch(value)
  if value > 0 {
    1
  } else {
    2
  }
}

pub fn loop_regions(flag : Bool, value : Int) -> Int {
  let mut current = value
  while flag {
    if current > 0 {
      current = current - 1
    } else {
      current = current + 1
    }
  }
  current
}

pub fn similar_branches(flag : Bool, value : Int) -> Int {
  if flag {
    if value > 0 {
      1
    } else {
      2
    }
  } else {
    if value < 0 {
      3
    } else {
      4
    }
  }
}

pub fn unsupported_match(value : Int) -> Int {
  match value {
    0 => 0
    _ => 1
  }
}
